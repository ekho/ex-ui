package image

import (
	"os"
	"reflect"
	"regexp"
	"strings"
	"testing"

	"github.com/goccy/go-yaml"
)

func TestBuildWorkflowsCannotPublishOnPushOrTag(t *testing.T) {
	secret := regexp.MustCompile(`(?i)\$\{\{[^}]*\bsecrets\s*[.\[]`)
	pinned := regexp.MustCompile(`@[0-9a-f]{40}$`)
	for _, name := range []string{"ci", "docker", "release", "publish"} {
		t.Run(name, func(t *testing.T) {
			data, err := os.ReadFile("../../.github/workflows/" + name + ".yml")
			if err != nil {
				t.Fatal(err)
			}
			if secret.Match(data) {
				t.Fatal("build workflow references repository secrets")
			}
			type permissions map[string]string
			var workflow struct {
				On          map[string]any `yaml:"on"`
				Permissions permissions    `yaml:"permissions"`
				Jobs        map[string]struct {
					Permissions permissions `yaml:"permissions"`
					Environment string      `yaml:"environment"`
					If          string      `yaml:"if"`
					Needs       any         `yaml:"needs"`
					Steps       []struct {
						Uses string         `yaml:"uses"`
						With map[string]any `yaml:"with"`
					} `yaml:"steps"`
				} `yaml:"jobs"`
			}
			if err := yaml.Unmarshal(data, &workflow); err != nil {
				t.Fatal(err)
			}
			if _, manual := workflow.On["workflow_dispatch"]; name != "ci" && (!manual || len(workflow.On) != 1) {
				t.Errorf("unexpected build triggers: %v", workflow.On)
			}
			if workflow.Permissions["contents"] != "read" {
				t.Error("missing read-only default")
			}
			for id, job := range workflow.Jobs {
				writer := name == "publish" && id == "publish"
				if writer {
					const guard = "success() && inputs.mode == 'publish' && github.ref == 'refs/heads/main' && github.actor == 'ekho' && github.triggering_actor == 'ekho'"
					if job.Environment != "release" || job.If != guard || !reflect.DeepEqual(job.Needs, []any{"package", "rehearsal", "clearance"}) {
						t.Fatal("write access requires the approved environment, owner and successful rehearsal")
					}
				}
				for level, grants := range []permissions{workflow.Permissions, job.Permissions} {
					for scope, access := range grants {
						if writer && level == 1 && (scope == "contents" || scope == "packages") && access == "write" {
							continue
						}
						if access != "read" && access != "none" {
							t.Fatalf("%s grants %s:%s", id, scope, access)
						}
					}
				}
				for _, step := range job.Steps {
					if step.Uses != "" && !pinned.MatchString(step.Uses) {
						t.Errorf("%s uses mutable action %s", id, step.Uses)
					}
					if strings.HasPrefix(step.Uses, "docker/build-push-action@") {
						output, _ := step.With["outputs"].(string)
						if step.With["push"] != false || !strings.HasPrefix(output, "type=oci,") || strings.Contains(output, "\n") {
							t.Fatalf("%s must only export a local OCI archive", id)
						}
					}
				}
			}
		})
	}
}

func TestImageInputsRequireImmutableReferences(t *testing.T) {
	from := regexp.MustCompile(`(?i)^FROM\s+(?:--platform=\S+\s+)?\S+@sha256:[0-9a-f]{64}(?:\s+AS\s+\S+)?$`)
	asset := regexp.MustCompile(`^[a-z0-9-]+ [0-9a-f]{64} https://github.com/[\w.-]+/[\w.-]+/releases/download/v?[0-9][0-9.]+/[\w.-]+$`)
	apk := regexp.MustCompile(`^[\w.+-]+=[0-9][\w.]*-r[0-9]+$`)
	for file, format := range map[string]*regexp.Regexp{
		"../../Dockerfile": from, "downloads.lock": asset,
		"runtime.apk.lock": apk, "builder.apk.lock": apk,
	} {
		data, err := os.ReadFile(file)
		if err != nil {
			t.Fatal(err)
		}
		for line := range strings.SplitSeq(strings.TrimSpace(string(data)), "\n") {
			line = strings.TrimSpace(line)
			if format == from && !strings.HasPrefix(strings.ToUpper(line), "FROM ") {
				continue
			}
			if !format.MatchString(line) {
				t.Errorf("%s: unpinned input %q", file, line)
			}
		}
	}
}
