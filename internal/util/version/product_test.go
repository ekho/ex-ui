package version

import "testing"

func TestProductReleaseRejectsForeignAndAmbiguousTags(t *testing.T) {
	for input, want := range map[string]bool{
		"0.1.0": true, "1.0.0-rc.12": true, "0.1": false, "v1.0.0": false, "1.0.0-rc.01": false, "1.0.0-rc.1.extra": false, "1.0.0-dev": false, "1.0.0+build": false, "01.0.0": false,
	} {
		if got := ValidProductRelease(input); got != want {
			t.Errorf("%q: got %v, want %v", input, got, want)
		}
	}
}
