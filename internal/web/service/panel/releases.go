package panel

import (
	"context"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"strings"
	"sync"
	"time"

	"golang.org/x/mod/semver"

	"github.com/mhsanaei/3x-ui/v3/internal/config"
	"github.com/mhsanaei/3x-ui/v3/internal/util/version"
	"github.com/mhsanaei/3x-ui/v3/internal/web/service"
)

type PanelUpdateInfo struct {
	Channel         string `json:"channel" example:"stable"`
	CurrentVersion  string `json:"currentVersion" example:"0.1.0"`
	UpstreamVersion string `json:"upstreamVersion" example:"3.13.5"`
	CurrentCommit   string `json:"currentCommit" example:"8c08ea60"`
	BuildDate       string `json:"buildDate" example:"2026-12-30T12:00:00Z"`
	LatestVersion   string `json:"latestVersion" example:"0.2.0"`
	ReleaseURL      string `json:"releaseUrl" example:"https://github.com/ekho/ex-ui/releases/tag/ex-v0.2.0"`
	State           string `json:"state" example:"available"`
	UpdateAvailable bool   `json:"updateAvailable" example:"true"`
	DockerImage     bool   `json:"dockerImage" example:"true"`
}

type releaseCache struct {
	mu              sync.Mutex
	url             string
	expires         time.Time
	stable, preview string
}

var releases = releaseCache{url: "https://api.github.com/repos/ekho/ex-ui/releases"}

func (s *PanelService) CheckReleases(ctx context.Context, rc, refresh bool) PanelUpdateInfo {
	return releases.check(ctx, config.GetProductVersion(), rc, refresh)
}

func (c *releaseCache) check(ctx context.Context, current string, rc, refresh bool) PanelUpdateInfo {
	info := PanelUpdateInfo{Channel: "stable", CurrentVersion: current, CurrentCommit: config.GetBuildCommit(), BuildDate: config.GetBuildDate(), UpstreamVersion: config.GetBaseVersion(), DockerImage: isDockerImage()}
	if rc {
		info.Channel = "rc"
	}
	c.mu.Lock()
	defer c.mu.Unlock()
	if refresh || time.Now().After(c.expires) {
		stable, preview, err := fetchReleases(ctx, c.url)
		if err != nil {
			c.expires = time.Time{}
			info.State = "unavailable"
			return info
		}
		c.stable, c.preview = stable, preview
		c.expires = time.Now().Add(6 * time.Hour)
	}
	latest := c.stable
	if rc {
		latest = c.preview
	}
	if latest == "" {
		info.State = "empty"
		return info
	}
	info.LatestVersion = latest
	info.ReleaseURL = "https://github.com/ekho/ex-ui/releases/tag/ex-v" + latest
	switch {
	case !version.ValidProductRelease(current):
		info.State = "dev"
	case semver.Compare("v"+latest, "v"+current) > 0:
		info.State = "available"
		info.UpdateAvailable = true
	case latest == current:
		info.State = "current"
	default:
		info.State = "ahead"
	}
	return info
}

func fetchReleases(ctx context.Context, endpoint string) (string, string, error) {
	ctx, cancel := context.WithTimeout(ctx, 10*time.Second)
	defer cancel()
	client := (&service.SettingService{}).NewProxiedHTTPClient(10 * time.Second)
	var stable, preview string
	for page := 1; ; page++ {
		req, err := http.NewRequestWithContext(ctx, http.MethodGet, fmt.Sprintf("%s?per_page=100&page=%d", endpoint, page), nil)
		if err != nil {
			return "", "", err
		}
		resp, err := client.Do(req)
		if err != nil {
			return "", "", err
		}
		data, err := io.ReadAll(io.LimitReader(resp.Body, (8<<20)+1))
		resp.Body.Close()
		if err != nil {
			return "", "", err
		}
		var list []struct {
			Tag        string `json:"tag_name"`
			Draft      bool   `json:"draft"`
			Prerelease bool   `json:"prerelease"`
		}
		if resp.StatusCode != http.StatusOK || len(data) > 8<<20 || json.Unmarshal(data, &list) != nil || list == nil {
			return "", "", fmt.Errorf("invalid release response (%s)", resp.Status)
		}
		for _, item := range list {
			v, ok := strings.CutPrefix(item.Tag, "ex-v")
			if !ok || item.Draft || !version.ValidProductRelease(v) {
				continue
			}
			rc := strings.Contains(v, "-rc.")
			if item.Prerelease && !rc {
				continue
			}
			if !rc && semver.Compare("v"+v, "v"+stable) > 0 {
				stable = v
			}
			if semver.Compare("v"+v, "v"+preview) > 0 {
				preview = v
			}
		}
		if !strings.Contains(resp.Header.Get("Link"), `rel="next"`) {
			return stable, preview, nil
		}
	}
}
