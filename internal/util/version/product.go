package version

import (
	"regexp"

	"golang.org/x/mod/semver"
)

var releaseFormat = regexp.MustCompile(`^[0-9]+\.[0-9]+\.[0-9]+(-rc\.[0-9]+)?$`)

// ValidProductRelease accepts only full ex-ui releases and numbered candidates.
func ValidProductRelease(v string) bool {
	return releaseFormat.MatchString(v) && semver.IsValid("v"+v)
}
