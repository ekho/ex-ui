package panel

import (
	"context"
	"fmt"
	"net/http"
	"net/http/httptest"
	"path/filepath"
	"testing"

	"github.com/mhsanaei/3x-ui/v3/internal/database/dbtest"
)

func TestReleaseListSelectsOnlyPublishedExUITags(t *testing.T) {
	dbtest.InitDB(t, filepath.Join(t.TempDir(), "x-ui.db"))
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Query().Get("per_page") != "100" {
			http.NotFound(w, r)
			return
		}
		if r.URL.Query().Get("page") == "1" {
			w.Header().Set("Link", `<https://example.invalid/>; rel="next"`)
			fmt.Fprint(w, `[{"tag_name":"ex-v0.9.9"}]`)
			return
		}
		fmt.Fprint(w, `[{"tag_name":"v3.13.5"},{"tag_name":"ex-v9.0.0","draft":true},{"tag_name":"ex-v4.0.0","prerelease":true},{"tag_name":"ex-v0.10.0","html_url":"https://example.org/bad"},{"tag_name":"ex-v1.0.0-rc.11","prerelease":true},{"tag_name":"ex-v1.0.0-rc.2","prerelease":true}]`)
	}))
	defer srv.Close()
	cache := releaseCache{url: srv.URL}
	for _, tc := range []struct {
		current       string
		rc            bool
		latest, state string
	}{
		{"0.9.9", false, "0.10.0", "available"},
		{"0.10.0", false, "0.10.0", "current"},
		{"0.11.0", false, "0.10.0", "ahead"},
		{"0.10.0", true, "1.0.0-rc.11", "available"},
		{"0.1.0-dev+abc1234", false, "0.10.0", "dev"},
	} {
		info := cache.check(context.Background(), tc.current, tc.rc, false)
		if info.LatestVersion != tc.latest || info.State != tc.state || info.UpdateAvailable != (tc.state == "available") || info.ReleaseURL != "https://github.com/ekho/ex-ui/releases/tag/ex-v"+tc.latest {
			t.Errorf("%+v: %+v", tc, info)
		}
	}
}

func TestRefreshDistinguishesEmptyFromFailureAndClearsNotification(t *testing.T) {
	dbtest.InitDB(t, filepath.Join(t.TempDir(), "x-ui.db"))
	bodies := make(chan string, 1)
	bodies <- `[{"tag_name":"ex-v0.2.0"}]`
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		select {
		case body := <-bodies:
			fmt.Fprint(w, body)
		default:
			http.Error(w, "unexpected fetch", http.StatusBadRequest)
		}
	}))
	defer srv.Close()
	cache := releaseCache{url: srv.URL}
	check := func(refresh bool, want string) {
		t.Helper()
		info := cache.check(context.Background(), "0.1.0", false, refresh)
		if info.State != want || info.UpdateAvailable != (want == "available") {
			t.Fatalf("want %s got %+v", want, info)
		}
	}
	check(false, "available")
	bodies <- `[]`
	check(false, "available")
	check(true, "empty")
	for _, body := range []string{"null", "{", "[] trailing"} {
		bodies <- body
		check(true, "unavailable")
	}
	srv.Close()
	check(true, "unavailable")
}
