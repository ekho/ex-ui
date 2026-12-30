package controller

import (
	"bytes"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"net/url"
	"os"
	"strings"
	"testing"

	"github.com/mhsanaei/3x-ui/v3/internal/config"
	"github.com/mhsanaei/3x-ui/v3/internal/util/wirecodec"
	"github.com/mhsanaei/3x-ui/v3/internal/util/wirecodec/nodepb"
	"github.com/mhsanaei/3x-ui/v3/internal/web/locale"

	"github.com/gin-gonic/gin"
	"google.golang.org/protobuf/proto"
)

func newPanelUpdateTestEngine() *gin.Engine {
	a := &ServerController{}
	engine := gin.New()
	engine.GET("/panel/api/server/getUpdateStatus", a.getUpdateStatus)
	engine.POST("/panel/api/server/updatePanel", a.updatePanel)
	return engine
}

func doPanelUpdateReq(t *testing.T, engine *gin.Engine, method, path string) hostEnvelope {
	t.Helper()
	req := httptest.NewRequest(method, path, nil)
	w := httptest.NewRecorder()
	engine.ServeHTTP(w, req)
	if w.Code != http.StatusOK {
		t.Fatalf("%s %s: status %d, body=%s", method, path, w.Code, w.Body.String())
	}
	var env hostEnvelope
	if err := json.Unmarshal(w.Body.Bytes(), &env); err != nil {
		t.Fatalf("%s %s: decode envelope: %v body=%s", method, path, err, w.Body.String())
	}
	return env
}

// TestGetUpdateStatus_NoStatusFileYet exercises the read-only status endpoint
// with no prior update having run: it must report "pending" (not an error),
// since a missing status file is an expected, ordinary state, not a failure.
func TestGetUpdateStatus_NoStatusFileYet(t *testing.T) {
	newHostTestDB(t)
	engine := newPanelUpdateTestEngine()

	env := doPanelUpdateReq(t, engine, http.MethodGet, "/panel/api/server/getUpdateStatus")
	if !env.Success {
		t.Fatalf("getUpdateStatus should always report success=true (it's a best-effort read): msg=%s", env.Msg)
	}
	var status struct {
		RunID string `json:"runId"`
		State string `json:"state"`
	}
	if err := json.Unmarshal(env.Obj, &status); err != nil {
		t.Fatalf("decode status: %v", err)
	}
	if status.State != "pending" {
		t.Fatalf("State = %q, want %q", status.State, "pending")
	}
}

// TestGetUpdateStatus_RunIdIsAlwaysAString is the regression test for the
// precision bug found in review: RunID is a 19-digit UnixNano timestamp, so
// it must round-trip over the wire as a JSON string, never a bare number -- a
// bare number would silently lose precision in JavaScript past
// Number.MAX_SAFE_INTEGER, breaking every future runId comparison on the
// frontend. Decoding into a Go string field below only succeeds if the wire
// value is actually a JSON string; a bare number there would fail to decode,
// so this test doubles as the wire-format check.
func TestGetUpdateStatus_RunIdIsAlwaysAString(t *testing.T) {
	newHostTestDB(t)
	engine := newPanelUpdateTestEngine()

	statusPath := config.GetUpdateStatusFilePath()
	body := `{"runId":"1735689600123456789","state":"success","exitCode":0,"finishedAt":1735689612}`
	if err := os.WriteFile(statusPath, []byte(body), 0o644); err != nil {
		t.Fatal(err)
	}

	env := doPanelUpdateReq(t, engine, http.MethodGet, "/panel/api/server/getUpdateStatus")
	var status struct {
		RunID string `json:"runId"`
		State string `json:"state"`
	}
	if err := json.Unmarshal(env.Obj, &status); err != nil {
		t.Fatalf("decode status (would fail here if runId were a bare JSON number instead of a string): %v, body=%s", err, env.Obj)
	}
	if status.RunID != "1735689600123456789" {
		t.Fatalf("RunID = %q, want %q", status.RunID, "1735689600123456789")
	}
	if status.State != "success" {
		t.Fatalf("State = %q, want %q", status.State, "success")
	}
}

func TestUpdatePanel_RefusalIsNotReportedAsStarted(t *testing.T) {
	t.Setenv("XUI_IN_DOCKER", "true")
	newHostTestDB(t)
	gin.SetMode(gin.TestMode)

	statusPath := config.GetUpdateStatusFilePath()
	sentinel := `{"runId":"77","state":"success","exitCode":0,"finishedAt":1700000000}`
	if err := os.WriteFile(statusPath, []byte(sentinel), 0o644); err != nil {
		t.Fatal(err)
	}

	engine := gin.New()
	engine.Use(func(c *gin.Context) {
		c.Set("I18n", func(_ locale.I18nType, key string, _ ...string) string { return key })
		if c.GetHeader("X-Test-Api-Authed") == "1" {
			c.Set("api_authed", true)
		}
	})
	engine.POST("/panel/api/server/updatePanel", (&ServerController{}).updatePanel)

	wantPrefix := "pages.index.panelUpdateFailedTitle (this panel runs from a Docker image"
	assertMsg := func(t *testing.T, msg string) {
		t.Helper()
		if !strings.HasPrefix(msg, wantPrefix) {
			t.Fatalf("msg = %q, want prefix %q", msg, wantPrefix)
		}
		if !strings.Contains(msg, "docker compose pull") || !strings.Contains(msg, "--build") {
			t.Fatalf("msg = %q, want image-pull and source-build guidance", msg)
		}
	}

	for _, tc := range []struct {
		name string
		form url.Values
	}{
		{name: "json_default"},
		{name: "json_stable", form: url.Values{"dev": {"false"}}},
		{name: "json_dev", form: url.Values{"dev": {"true"}}},
	} {
		t.Run(tc.name, func(t *testing.T) {
			var body *strings.Reader
			if tc.form != nil {
				body = strings.NewReader(tc.form.Encode())
			} else {
				body = strings.NewReader("")
			}
			req := httptest.NewRequest(http.MethodPost, "/panel/api/server/updatePanel", body)
			if tc.form != nil {
				req.Header.Set("Content-Type", "application/x-www-form-urlencoded")
			}
			w := httptest.NewRecorder()
			engine.ServeHTTP(w, req)
			if w.Code != http.StatusOK {
				t.Fatalf("status %d, body=%s", w.Code, w.Body.String())
			}
			var env hostEnvelope
			if err := json.Unmarshal(w.Body.Bytes(), &env); err != nil {
				t.Fatalf("decode envelope: %v body=%s", err, w.Body.String())
			}
			if env.Success {
				t.Fatalf("success = true, want false: msg=%q", env.Msg)
			}
			assertMsg(t, env.Msg)
			if len(env.Obj) != 0 && string(env.Obj) != "null" {
				t.Fatalf("refused update must not return obj/runId: got %s", env.Obj)
			}
		})
	}

	f, tr := false, true
	for _, tc := range []struct {
		name  string
		pbReq *nodepb.UpdatePanelRequest
	}{
		{name: "protobuf_accept_only"},
		{name: "protobuf_default", pbReq: &nodepb.UpdatePanelRequest{}},
		{name: "protobuf_stable", pbReq: &nodepb.UpdatePanelRequest{Dev: &f}},
		{name: "protobuf_dev", pbReq: &nodepb.UpdatePanelRequest{Dev: &tr}},
	} {
		t.Run(tc.name, func(t *testing.T) {
			var wire []byte
			if tc.pbReq != nil {
				var err error
				wire, err = proto.Marshal(tc.pbReq)
				if err != nil {
					t.Fatal(err)
				}
			}
			req := httptest.NewRequest(http.MethodPost, "/panel/api/server/updatePanel", bytes.NewReader(wire))
			req.Header.Set("X-Test-Api-Authed", "1")
			req.Header.Set("Accept", wirecodec.MediaTypeProtobuf)
			if tc.pbReq != nil {
				req.Header.Set("Content-Type", wirecodec.MediaTypeProtobuf)
			}
			w := httptest.NewRecorder()
			engine.ServeHTTP(w, req)
			if w.Code != http.StatusOK {
				t.Fatalf("status %d, body=%s", w.Code, w.Body.String())
			}
			if ct := w.Header().Get("Content-Type"); !wirecodec.IsProtobufMediaType(ct) {
				t.Fatalf("Content-Type = %q, want protobuf", ct)
			}
			var pbEnv nodepb.Envelope
			if err := proto.Unmarshal(w.Body.Bytes(), &pbEnv); err != nil {
				t.Fatalf("unmarshal protobuf envelope: %v", err)
			}
			if pbEnv.GetSuccess() {
				t.Fatalf("protobuf success = true, want false: msg=%q", pbEnv.GetMsg())
			}
			assertMsg(t, pbEnv.GetMsg())
			if pbEnv.GetObj() != nil || pbEnv.GetUpdatePanel() != nil {
				t.Fatalf("refused protobuf update must not carry payload/runId: %+v", pbEnv.GetObj())
			}
		})
	}

	gotStatus, err := os.ReadFile(statusPath)
	if err != nil {
		t.Fatal(err)
	}
	if string(gotStatus) != sentinel {
		t.Fatalf("status file mutated on refusal: got %s, want %s", gotStatus, sentinel)
	}
}
