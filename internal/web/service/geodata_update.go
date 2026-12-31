package service

import (
	"compress/gzip"
	"context"
	"crypto/sha256"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"maps"
	"net"
	"net/http"
	"net/url"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"sync"
	"time"

	"github.com/robfig/cron/v3"

	"github.com/mhsanaei/3x-ui/v3/internal/config"
	"github.com/mhsanaei/3x-ui/v3/internal/database"
	"github.com/mhsanaei/3x-ui/v3/internal/logger"
	"github.com/mhsanaei/3x-ui/v3/internal/util/netproxy"
	"github.com/mhsanaei/3x-ui/v3/internal/util/netsafe"
	"github.com/mhsanaei/3x-ui/v3/internal/xray"
	"github.com/mhsanaei/3x-ui/v3/internal/xray/geodata"
)

const geoBridge = "ex-ui-geodata"

var geoUpdateLock sync.Mutex

func publicGeoURL(u *url.URL) bool {
	if u == nil || u.Scheme != "https" || u.Hostname() == "" || u.User != nil || u.Fragment != "" {
		return false
	}
	ip := net.ParseIP(u.Hostname())
	return ip == nil || !netsafe.IsBlockedIP(ip)
}

func checkGeoSources(g xrayGeodataSchedule) error {
	seen := map[string]bool{}
	for _, a := range g.Assets {
		if !mainGeofile(a.File) {
			if mainGeofile(strings.ToLower(filepath.Base(strings.ReplaceAll(a.File, "\\", "/")))) {
				return errors.New("invalid geodata filename")
			}
			continue
		}
		if seen[a.File] {
			return fmt.Errorf("duplicate geodata source for %s", a.File)
		}
		seen[a.File] = true
		if a.URL != "" {
			u, err := url.Parse(a.URL)
			if err != nil || !publicGeoURL(u) {
				return errors.New("geodata requires a public HTTPS URL without credentials")
			}
		}
	}
	return nil
}

func (s *ServerService) geoSettings() (xrayGeodataSchedule, error) {
	raw, err := s.settingService.GetXrayConfigTemplate()
	var cfg struct {
		Geodata xrayGeodataSchedule `json:"geodata"`
	}
	if err != nil {
		return cfg.Geodata, err
	}
	if err = json.Unmarshal([]byte(raw), &cfg); err != nil {
		return cfg.Geodata, err
	}
	return cfg.Geodata, checkGeoSources(cfg.Geodata)
}

func geoSources(wanted map[string]geofileEntry, g xrayGeodataSchedule) map[string]geofileEntry {
	result := maps.Clone(wanted)
	statuses := GeodataStatus()
	for name, entry := range wanted {
		if !mainGeofile(name) {
			continue
		}
		source := ""
		for _, a := range g.Assets {
			if a.File == name {
				source = a.URL
			}
		}
		if source == entry.latestURL() {
			continue
		}
		if source != "" {
			result[name] = geofileEntry{source, "", name}
		}
		for _, repo := range []string{"https://github.com/Loyalsoldier/v2ray-rules-dat", "https://github.com/runetfreedom/russia-v2ray-rules-dat"} {
			option := geofileEntry{repo, name, name}
			if source == option.latestURL() || source == "" && statuses[name].Provider == geodataProvider(repo) {
				result[name] = option
			}
		}
	}
	return result
}

// Only the running config loses the primary assets. Editors still see the full template.
func splitGeodataSchedule(cfg *xray.Config) {
	g, ok := decodeGeodataConfig(cfg.Geodata)
	if !ok || !slices.ContainsFunc(g.Assets, func(a GeodataSource) bool { return mainGeofile(a.File) }) {
		return
	}
	var fields map[string]json.RawMessage
	var assets []json.RawMessage
	if json.Unmarshal(cfg.Geodata, &fields) != nil || json.Unmarshal(fields["assets"], &assets) != nil {
		return
	}
	var extras []json.RawMessage
	for i, a := range g.Assets {
		if !mainGeofile(a.File) {
			extras = append(extras, assets[i])
		}
	}
	if len(extras) == 0 {
		cfg.Geodata = nil
	} else {
		fields["assets"], _ = json.Marshal(extras)
		cfg.Geodata, _ = json.Marshal(fields)
	}
	if g.Outbound != "" {
		injectEgress(cfg, g.Outbound, geoBridge)
	}
}

type GeodataJob struct {
	Location *time.Location
	spec     string
	next     time.Time
}

func (j *GeodataJob) Run() {
	if err := j.tick(time.Now().In(j.Location)); err != nil {
		logger.Warning("scheduled geodata update: ", err)
	}
}

func (j *GeodataJob) tick(now time.Time) error {
	s := &ServerService{}
	g, err := s.geoSettings()
	if err != nil {
		return err
	}
	wanted := map[string]geofileEntry{}
	for _, a := range g.Assets {
		if mainGeofile(a.File) {
			wanted[a.File] = geofileAllowlist[a.File]
		}
	}
	if len(wanted) == 0 || g.Cron == nil || *g.Cron == "" {
		j.spec = ""
		return nil
	}
	schedule, err := cron.ParseStandard(*g.Cron)
	if err != nil {
		return err
	}
	if j.spec != *g.Cron {
		j.spec = *g.Cron
		start := now.Truncate(time.Minute).Add(-time.Second)
		if _, interval := schedule.(cron.ConstantDelaySchedule); interval {
			start = now
		}
		j.next = schedule.Next(start)
	}
	if now.Before(j.next) || j.next.IsZero() {
		return nil
	}
	j.next = schedule.Next(now)
	if isManuallyStopped.Load() {
		return nil
	}
	return s.updateGeofiles(wanted, g)
}

func (s *ServerService) updateGeofiles(wanted map[string]geofileEntry, g xrayGeodataSchedule) error {
	_, failures := s.runGeofiles(geoSources(wanted, g), g.Outbound, restartXrayAfterGeofileUpdate)
	if len(failures) > 0 {
		return errors.New(strings.Join(failures, "\r\n"))
	}
	return nil
}

func (s *ServerService) geoClient(outbound string) (*http.Client, error) {
	if outbound == "" {
		return s.settingService.NewProxiedHTTPClient(0), nil
	}
	proxy, err := egressBridgeURL(geoBridge, outbound)
	if err != nil || proxy == "" {
		return nil, errors.New("geodata outbound unavailable")
	}
	return netproxy.NewHTTPClient(proxy, 0)
}

func (s *ServerService) stageCustom(ctx context.Context, client *http.Client, entries []geofileEntry, dir, stage string) ([]stagedGeofile, error) {
	transport, ok := client.Transport.(*http.Transport)
	if !ok {
		return nil, errors.New("geodata transport unavailable")
	}
	tr := transport.Clone()
	tr.Proxy = nil
	tr.DialContext = func(ctx context.Context, network, addr string) (net.Conn, error) {
		return netsafe.GuardedDial(ctx, network, addr, transport.DialContext)
	}
	defer tr.CloseIdleConnections()
	guarded := &http.Client{Transport: tr, Timeout: 10 * time.Minute, CheckRedirect: func(req *http.Request, via []*http.Request) error {
		if !publicGeoURL(req.URL) || len(via) >= 10 {
			return errors.New("unsafe geodata redirect")
		}
		return nil
	}}
	files, err := s.stageGeofiles(ctx, guarded, entries, dir, stage, func(e geofileEntry) string { return e.Repo })
	if err != nil {
		return nil, errors.New("custom HTTPS geodata download or checksum verification failed")
	}
	for i := range files {
		files[i].version = ""
	}
	return files, nil
}

func checkGeoReferences(cfg *xray.Config, dir string) error {
	store := geodata.NewStore(dir)
	files, err := store.ListFiles()
	if err != nil {
		return err
	}
	kinds := map[string]geodata.GeoKind{}
	for _, f := range files {
		if f.Error != "" || f.Categories == 0 || strings.HasPrefix(f.Name, "geoip") && f.Kind != geodata.KindIP || strings.HasPrefix(f.Name, "geosite") && f.Kind != geodata.KindSite {
			return fmt.Errorf("invalid %s database", f.Name)
		}
		kinds[f.Name] = f.Kind
	}
	missing := map[string]bool{}
	visitConfigStrings(cfg, map[string]struct{}{}, func(value string) {
		for part := range strings.SplitSeq(value, ",") {
			token := strings.TrimSpace(part)
			for _, kind := range []geodata.GeoKind{geodata.KindIP, geodata.KindSite} {
				ref, err := geodata.ParseReference(token, kind)
				if err != nil || ref.File == "" || kinds[ref.File] != kind {
					continue
				}
				cat, err := store.Lookup(ref.File, ref.Code)
				if err != nil || unknownAttributes(cat, ref.Attributes) != "" {
					missing[token] = true
				}
			}
		}
	})
	if len(missing) > 0 {
		return errors.New("missing geodata: " + strings.Join(slices.Sorted(maps.Keys(missing)), ", "))
	}
	return nil
}

var validateGeofileUpdate = func(s *ServerService, stage string) error {
	cfg, err := s.xrayService.getXrayConfig(database.GetDB(), true)
	if err != nil {
		return err
	}
	defer panelOpenVPN.Release(cfg.OpenVPN)
	if err = checkGeoReferences(cfg, stage); err != nil {
		return err
	}
	return xray.PreflightWithAssets(cfg, stage)
}

func (s *ServerService) applyGeofiles(files []stagedGeofile, stage string, restart func(*ServerService) error) error {
	dir := config.GetGeodataFolderPath()
	entries, err := os.ReadDir(dir)
	if err != nil {
		return err
	}
	backup, err := os.MkdirTemp(dir, ".ex-ui-geodata-previous-")
	if err != nil {
		return err
	}
	keep := false
	defer func() {
		if !keep {
			_ = os.RemoveAll(backup)
		}
	}()
	old := map[string]string{}
	for _, entry := range entries {
		name := entry.Name()
		if !strings.HasSuffix(name, ".dat") || !entry.Type().IsRegular() {
			continue
		}
		src := filepath.Join(dir, name)
		dest := filepath.Join(backup, name)
		if err = os.Link(src, dest); err != nil {
			return err
		}
		old[src] = dest
		if err = os.Link(src, filepath.Join(stage, name)); err != nil && !errors.Is(err, os.ErrExist) {
			return err
		}
	}
	if restart != nil {
		if _, _, err = s.inboundService.AddTraffic(nil, nil); err != nil {
			return err
		}
		lock.Lock()
		defer lock.Unlock()
		if err = validateGeofileUpdate(s, stage); err != nil {
			return err
		}
	}
	rollback := func(n int, cause error) error {
		for _, file := range files[:n] {
			var restore error
			if prev, ok := old[file.destPath]; ok {
				restore = os.Rename(prev, file.destPath)
			} else {
				restore = os.Remove(file.destPath)
			}
			if restore != nil {
				keep = true
				cause = errors.Join(cause, fmt.Errorf("geodata rollback: %w", restore))
			}
		}
		return cause
	}
	for i, file := range files {
		if err = os.Rename(file.stagePath, file.destPath); err != nil {
			return rollback(i, err)
		}
	}
	if restart == nil {
		return nil
	}
	if err = restart(s); err != nil {
		err = rollback(len(files), fmt.Errorf("failed to start Xray: %w", err))
		if !keep {
			err = errors.Join(err, restart(s))
		}
		return err
	}
	keep = true
	for _, entry := range entries {
		if suffix, ok := strings.CutPrefix(entry.Name(), ".ex-ui-geodata-previous-"); entry.IsDir() && ok && suffix != "" && strings.Trim(suffix, "0123456789") == "" {
			_ = os.RemoveAll(filepath.Join(dir, entry.Name()))
		}
	}
	return nil
}

var errGeoNoChecksum = errors.New("download geofile checksum: unexpected HTTP 404")

func unpackGeo(name string) error {
	f, err := os.Open(name)
	if err != nil {
		return err
	}
	defer f.Close()
	reader, err := gzip.NewReader(f)
	if err != nil {
		return err
	}
	defer reader.Close()
	dst, err := os.Create(name + ".unpacked")
	if err != nil {
		return err
	}
	n, err := io.Copy(dst, io.LimitReader(reader, maxGeofileBytes+1))
	if closeErr := dst.Close(); err == nil {
		err = closeErr
	}
	if err != nil {
		return err
	}
	if n > maxGeofileBytes {
		return errors.New("unpacked geodata too large")
	}
	return os.Rename(dst.Name(), name)
}

func sameGeoContents(a, b string) bool {
	info, err := os.Lstat(a)
	if err != nil || !info.Mode().IsRegular() || info.Size() > maxGeofileBytes {
		return false
	}
	other, err := os.Stat(b)
	if err != nil || other.Size() != info.Size() {
		return false
	}
	var hashes [2]string
	for i, name := range []string{a, b} {
		f, err := os.Open(name)
		if err != nil {
			return false
		}
		h := sha256.New()
		_, err = io.Copy(h, f)
		f.Close()
		if err != nil {
			return false
		}
		hashes[i] = string(h.Sum(nil))
	}
	return hashes[0] == hashes[1]
}
