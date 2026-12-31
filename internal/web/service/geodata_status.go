package service

import (
	"crypto/sha256"
	"encoding/json"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"time"

	"github.com/mhsanaei/3x-ui/v3/internal/logger"
)

type geodataStatus struct {
	Size     int64  `json:"size"`
	Modified int64  `json:"modified"`
	Provider string `json:"provider"`
	Version  string `json:"version"`
	Updated  int64  `json:"updated"`
	Result   string `json:"result"`
}

func mainGeofile(name string) bool { return name == "geoip.dat" || name == "geosite.dat" }

func geodataProvider(repo string) string {
	switch repo {
	case "https://github.com/v2fly/geoip", "https://github.com/v2fly/domain-list-community":
		return "V2Fly"
	case "https://github.com/Loyalsoldier/v2ray-rules-dat":
		return "Loyalsoldier"
	case "https://github.com/runetfreedom/russia-v2ray-rules-dat":
		return "RunetFreedom"
	default:
		return "HTTPS"
	}
}

func readGeoStatus(path string) geodataStatus {
	var status geodataStatus
	if b, err := os.ReadFile(path + ".status.json"); err == nil {
		_ = json.Unmarshal(b, &status)
	}
	return status
}

// Never persist a download URL, which may contain a private token.
func recordGeoStatus(path, repo, version string, success bool) {
	if !mainGeofile(filepath.Base(path)) {
		return
	}
	status := readGeoStatus(path)
	status.Result = "fail"
	if success {
		info, err := os.Stat(path)
		if err != nil {
			return
		}
		status = geodataStatus{Size: info.Size(), Modified: info.ModTime().UnixNano(), Provider: geodataProvider(repo), Version: version, Updated: time.Now().Unix(), Result: "success"}
	}
	file, err := os.CreateTemp(filepath.Dir(path), ".geo-status-*")
	if err != nil {
		logger.Warning("geodata status: ", err)
		return
	}
	defer os.Remove(file.Name())
	err = json.NewEncoder(file).Encode(status)
	if closeErr := file.Close(); err == nil {
		err = closeErr
	}
	if err == nil {
		err = os.Rename(file.Name(), path+".status.json")
	}
	if err != nil {
		logger.Warning("geodata status: ", err)
	}
}

var initialGeoCache sync.Map

// Identify only exact bundled or migrated bytes. A file timestamp alone cannot establish provenance.
func initialGeoStatus(path string, info os.FileInfo) geodataStatus {
	if cached, ok := initialGeoCache.Load(path); ok {
		item := cached.(geodataStatus)
		if item.Modified == info.ModTime().UnixNano() && item.Size == info.Size() {
			return item
		}
	}
	item := geodataStatus{Size: info.Size(), Modified: info.ModTime().UnixNano()}
	f, err := os.Open(path)
	if err != nil {
		return item
	}
	defer f.Close()
	sum := sha256.New()
	if _, err = io.Copy(sum, f); err != nil {
		return item
	}
	digest := fmt.Sprintf("%x", sum.Sum(nil))
	switch digest {
	case "ee2eef2e340ee28729eb2a81929e20fc4662a98151f893f1a04bf4b275606ffc", "24de91c4c32051e2f8425a6596b3575374b3afe5a1fd22379d394451d78c977e":
		item.Provider, item.Version = "Loyalsoldier", "202612300323"
	default:
		lock, _ := os.ReadFile(filepath.Join("/app", "licenses", "geodata", "downloads.lock"))
		for line := range strings.SplitSeq(string(lock), "\n") {
			cols := strings.Fields(line)
			if len(cols) == 3 && cols[0]+".dat" == filepath.Base(path) && cols[1] == digest {
				item.Provider = "V2Fly"
				item.Version, _ = geofileTagFromLocation(cols[2])
			}
		}
	}
	initialGeoCache.Store(path, item)
	return item
}

func GeodataStatus() map[string]geodataStatus {
	result := map[string]geodataStatus{}
	for _, name := range []string{"geoip.dat", "geosite.dat"} {
		path := filepath.Join(assetDir(), name)
		status := readGeoStatus(path)
		info, err := os.Lstat(path)
		if err != nil || !info.Mode().IsRegular() || info.Size() > maxGeofileBytes {
			result[name] = geodataStatus{Result: status.Result}
			continue
		}
		if status.Modified != info.ModTime().UnixNano() || status.Size != info.Size() {
			current := initialGeoStatus(path, info)
			if status.Result == "fail" {
				current.Result = status.Result
			}
			status = current
		}
		result[name] = status
	}
	return result
}
