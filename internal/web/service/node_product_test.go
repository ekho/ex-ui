package service

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"

	"google.golang.org/protobuf/proto"

	"github.com/mhsanaei/3x-ui/v3/internal/util/wirecodec"
	"github.com/mhsanaei/3x-ui/v3/internal/util/wirecodec/nodepb"
)

func TestHeartbeatProductMetadataClearsOnLegacyDowngrade(t *testing.T) {
	for _, format := range []string{"application/json", wirecodec.MediaTypeProtobuf} {
		t.Run(format, func(t *testing.T) {
			setupConflictDB(t)
			replies := make(chan []byte, 1)
			srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
				w.Header().Set("Content-Type", format)
				select {
				case body := <-replies:
					_, _ = w.Write(body)
				default:
					w.WriteHeader(http.StatusBadRequest)
				}
			}))
			t.Cleanup(srv.Close)
			node := reconcileTestNode(t, srv, "child", "all", nil)
			svc := new(NodeService)
			for _, metadata := range []string{`,"product":"ex-ui","productVersion":"0.1.0","revision":"1234abcd"`, ``} {
				var status Status
				if err := json.Unmarshal([]byte(`{"panelVersion":"3.13.0","panelGuid":"child"`+metadata+`}`), &status); err != nil {
					t.Fatal(err)
				}
				var body []byte
				var err error
				if format == wirecodec.MediaTypeProtobuf {
					body, err = proto.Marshal(&nodepb.Envelope{Success: true, Obj: &nodepb.Envelope_ServerStatus{ServerStatus: &nodepb.ServerStatusResponse{Status: ServerStatusToProto(&status)}}})
				} else {
					body, err = json.Marshal(map[string]any{"success": true, "obj": status})
				}
				if err != nil {
					t.Fatal(err)
				}
				replies <- body
				patch, err := svc.Probe(t.Context(), node)
				if err != nil {
					t.Fatal(err)
				}
				if ok, err := svc.UpdateHeartbeatForEnrollment(t.Context(), node, patch); err != nil || !ok {
					t.Fatalf("heartbeat accepted=%v err=%v", ok, err)
				}
				children, err := svc.LocalDescendants()
				if err != nil || len(children) != 1 {
					t.Fatalf("descendants=%v err=%v", children, err)
				}
				raw, err := json.Marshal(children[0])
				if err != nil {
					t.Fatal(err)
				}
				var fields map[string]any
				if err := json.Unmarshal(raw, &fields); err != nil {
					t.Fatal(err)
				}
				if fields["panelVersion"] != "3.13.0" {
					t.Fatalf("compatibility version changed: %s", raw)
				}
				for key, want := range map[string]string{"product": "ex-ui", "productVersion": "0.1.0", "revision": "1234abcd"} {
					got, present := fields[key]
					if (metadata == "" && present) || (metadata != "" && got != want) {
						t.Fatalf("status %s yielded %s=%v", metadata, key, got)
					}
				}
			}
		})
	}
}
