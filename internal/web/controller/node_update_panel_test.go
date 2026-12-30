package controller

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/gin-gonic/gin"

	"github.com/mhsanaei/3x-ui/v3/internal/database"
	"github.com/mhsanaei/3x-ui/v3/internal/database/model"
	"github.com/mhsanaei/3x-ui/v3/internal/web/locale"
)

func TestPanelInstallRoutesRequireManualUpdate(t *testing.T) {
	newHostTestDB(t)
	t.Setenv("XUI_IN_DOCKER", "false")
	engine := gin.New()
	engine.Use(func(c *gin.Context) {
		c.Set("I18n", func(_ locale.I18nType, key string, _ ...string) string { return key })
	})
	engine.POST("/nodes", (&NodeController{}).updatePanel)
	engine.POST("/server", (&ServerController{}).updatePanel)
	for _, path := range []string{"/nodes", "/server"} {
		t.Run(path, func(t *testing.T) {
			req := httptest.NewRequest(http.MethodPost, path, strings.NewReader(`{"ids":[123],"channel":"stable"}`))
			req.Header.Set("Content-Type", "application/json")
			w := httptest.NewRecorder()
			engine.ServeHTTP(w, req)
			var got hostEnvelope
			if err := json.Unmarshal(w.Body.Bytes(), &got); err != nil {
				t.Fatal(err)
			}
			if got.Success || !strings.Contains(got.Msg, "manual update required") || (len(got.Obj) > 0 && string(got.Obj) != "null") {
				t.Fatalf("expected manual refusal without dispatch or run ID: %s", w.Body)
			}
		})
	}
}

func TestGetPanelUpdateInfoInvalidChannelRejected(t *testing.T) {
	newHostTestDB(t)
	engine := gin.New()
	engine.GET("/panel/api/server/getPanelUpdateInfo", (&ServerController{}).getPanelUpdateInfo)

	env := doPanelUpdateReq(t, engine, http.MethodGet, "/panel/api/server/getPanelUpdateInfo?channel=bogus")
	if env.Success || !strings.Contains(env.Msg, "invalid update channel") {
		t.Fatalf("invalid channel should fail: %+v", env)
	}
}

func TestDevPreferenceDoesNotOptIntoRC(t *testing.T) {
	newHostTestDB(t)
	if err := database.GetDB().Create(&model.Setting{Key: "devChannelEnable", Value: "true"}).Error; err != nil {
		t.Fatal(err)
	}
	server := new(ServerController)
	if enabled, err := server.settingService.GetRCChannelEnable(); err != nil || enabled {
		t.Fatalf("legacy setting enabled RC: %v, %v", enabled, err)
	}
	engine := gin.New()
	engine.Use(func(c *gin.Context) {
		c.Set("I18n", func(_ locale.I18nType, key string, _ ...string) string { return key })
	})
	engine.POST("/channel", server.setUpdateChannel)
	req := httptest.NewRequest(http.MethodPost, "/channel", strings.NewReader("rc=true"))
	req.Header.Set("Content-Type", "application/x-www-form-urlencoded")
	w := httptest.NewRecorder()
	engine.ServeHTTP(w, req)
	if enabled, err := server.settingService.GetRCChannelEnable(); err != nil || !enabled {
		t.Fatalf("explicit opt-in failed: %v, %v, %s", enabled, err, w.Body)
	}
}
