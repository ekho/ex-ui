package config

import (
	"os/exec"
	"strings"
	"testing"
)

func TestBuildFlagsRejectAmbiguousReleaseIdentities(t *testing.T) {
	if _, err := exec.LookPath("sh"); err != nil {
		t.Skip("building distribution artifacts requires sh")
	}
	v := strings.TrimSpace(productVersion)
	for _, tt := range []struct {
		ref, explicit, want string
	}{
		{"refs/heads/main", "", "releaseVersion="},
		{"refs/tags/v3.13.5", "", "releaseVersion="},
		{"refs/tags/ex-v" + v, "", "releaseVersion=" + v},
		{"refs/tags/ex-v" + v + "-rc.2", "", "releaseVersion=" + v + "-rc.2"},
		{"refs/tags/ex-v" + v + "-rc.02", "", "invalid EX_UI_VERSION"},
		{"refs/tags/ex-v" + v + ".4", "", "invalid EX_UI_VERSION"},
		{"refs/tags/ex-v9" + v, "", "tag differs from ex-ui-version"},
		{"", "dev -X other.value=bad", "invalid EX_UI_VERSION"},
	} {
		t.Run(tt.ref+tt.explicit, func(t *testing.T) {
			cmd := exec.Command("sh", "build-flags.sh", tt.ref)
			cmd.Env = []string{"EX_UI_VERSION=" + tt.explicit, "BUILD_COMMIT=ab123456", "BUILD_DATE=2026-01-02T03:04:05Z"}
			out, err := cmd.CombinedOutput()
			if strings.HasPrefix(tt.want, "releaseVersion=") {
				if err != nil || !strings.HasSuffix(strings.TrimSpace(string(out)), "."+tt.want) {
					t.Fatalf("unexpected flags: %s (%v)", out, err)
				}
			} else if err == nil || strings.TrimSpace(string(out)) != tt.want {
				t.Fatalf("expected %q, got %s (%v)", tt.want, out, err)
			}
		})
	}
}
