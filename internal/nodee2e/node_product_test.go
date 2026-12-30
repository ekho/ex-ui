package nodee2e

import (
	"encoding/json"
	"fmt"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/mhsanaei/3x-ui/v3/internal/config"
)

// Build the test and XUI_NODE_E2E_BINARY with the same version flags.
// XUI_NODE_E2E_UPSTREAM_BINARY is an unmodified 3x-ui v3.13.5 build.
func TestMixedProductSyncKeepsBaseAndRejectsLegacyPanelUpdate(t *testing.T) {
	current := panelBinary(t)
	upstream := os.Getenv("XUI_NODE_E2E_UPSTREAM_BINARY")
	if upstream == "" {
		t.Skip("set XUI_NODE_E2E_UPSTREAM_BINARY to 3x-ui v3.13.5")
	}
	upstream, err := filepath.Abs(upstream)
	if err != nil {
		t.Fatal(err)
	}
	type identity struct {
		PanelVersion   string `json:"panelVersion"`
		Product        string `json:"product"`
		ProductVersion string `json:"productVersion"`
		Revision       string `json:"revision"`
	}
	legacy := identity{PanelVersion: "3.13.5"}
	fork := identity{PanelVersion: config.GetBaseVersion(), Product: "ex-ui", ProductVersion: config.GetProductVersion(), Revision: config.GetBuildCommit()}
	for _, tc := range []struct {
		name, masterBin, nodeBin string
		masterID, nodeID         identity
	}{
		{"ex-ui master", current, upstream, fork, legacy},
		{"3x-ui master", upstream, current, legacy, fork},
	} {
		t.Run(tc.name, func(t *testing.T) {
			master := newPanel(t, tc.masterBin, "master")
			node := newPanel(t, tc.nodeBin, "node")
			for _, p := range []*panel{master, node} {
				p.start()
				want := tc.masterID
				if p == node {
					want = tc.nodeID
				}
				var got identity
				if err := json.Unmarshal(p.call(http.MethodGet, "/panel/api/server/status", nil), &got); err != nil || got != want {
					t.Fatalf("%s identity = %+v, want %+v (err=%v)", p.name, got, want, err)
				}
			}

			// Give the legacy master permission to update, so an authorization error cannot mask a regression.
			master.call(http.MethodPost, "/panel/api/nodes/add", map[string]any{
				"name": node.name, "scheme": "http", "address": "127.0.0.1", "port": node.port,
				"basePath": "/", "apiToken": node.token, "enable": true, "allowPrivateAddress": true,
			})
			waitNothingPending(t, master)
			var peers []struct {
				ID int `json:"id"`
				identity
			}
			if err := json.Unmarshal(master.call(http.MethodGet, "/panel/api/nodes/list", nil), &peers); err != nil || len(peers) != 1 || peers[0].ID <= 0 || peers[0].identity != (identity{PanelVersion: tc.nodeID.PanelVersion}) {
				t.Fatalf("master must see compatible peer without product metadata: %+v err=%v", peers, err)
			}
			id, port := peers[0].ID, freePort(t)
			master.call(http.MethodPost, "/panel/api/inbounds/add", vlessInbound("mixed", port, &id, vlessClient("mixed@example.com")))
			eventually(t, settleTimeout, "node receives master's client", func() (bool, string) {
				ib, found := node.inboundOnPort(port)
				return found && ib.client("mixed@example.com") != nil, fmt.Sprintf("found=%t emails=%v", found, ib.emails())
			})

			if tc.nodeID == fork {
				var results []struct {
					ID    int    `json:"id"`
					OK    bool   `json:"ok"`
					Error string `json:"error"`
				}
				raw := master.call(http.MethodPost, "/panel/api/nodes/updatePanel", map[string]any{"ids": []int{id}})
				if err := json.Unmarshal(raw, &results); err != nil || len(results) != 1 || results[0].ID != id || results[0].OK || !strings.Contains(results[0].Error, "manual update required: install ex-ui on the host") {
					t.Fatalf("legacy master must report ex-ui's explicit refusal: %s err=%v", raw, err)
				}
			}
		})
	}
}

func TestMasterFirstUpgradePreservesClientAndResumesSync(t *testing.T) {
	current := panelBinary(t)
	legacy := os.Getenv("XUI_NODE_E2E_UPSTREAM_BINARY")
	if legacy == "" {
		t.Skip("requires a 3x-ui v3.13.5 binary")
	}
	master := newPanel(t, legacy, "master")
	node := newPanel(t, legacy, "node")
	node.start()
	master.start()
	master.call(http.MethodPost, "/panel/api/nodes/add", map[string]any{
		"name": node.name, "scheme": "http", "address": "127.0.0.1", "port": node.port,
		"basePath": "/", "apiToken": node.token, "enable": true, "allowPrivateAddress": true,
	})
	waitNothingPending(t, master)
	var peers []struct{ ID int }
	raw := master.call(http.MethodGet, "/panel/api/nodes/list", nil)
	if err := json.Unmarshal(raw, &peers); err != nil || len(peers) != 1 || peers[0].ID <= 0 {
		t.Fatalf("expected one persisted peer, got %s (%v)", raw, err)
	}
	clients := make(map[int]string)
	for _, next := range []*panel{nil, master, node} {
		if next != nil {
			next.stop()
			next.upgrade(current)
			next.start()
		}
		port := freePort(t)
		email := fmt.Sprintf("upgrade-%d@example.com", port)
		clients[port] = email
		master.call(http.MethodPost, "/panel/api/inbounds/add", vlessInbound(email, port, &peers[0].ID, vlessClient(email)))
		for wantPort, wantEmail := range clients {
			eventually(t, settleTimeout, wantEmail, func() (bool, string) {
				ib, found := node.inboundOnPort(wantPort)
				return found && ib.client(wantEmail) != nil, fmt.Sprintf("port=%d found=%t", wantPort, found)
			})
		}
	}
}
