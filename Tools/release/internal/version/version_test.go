package version

import "testing"

func TestOrderIsByNumbers(t *testing.T) {
	cases := []struct {
		a, b string
		want int
	}{
		{"0.1.10", "0.1.9", 1},
		{"0.1.9", "0.1.10", -1},
		{"0.1.3", "0.1.3", 0},
		{"0.1", "0.1.0", -1},
		{"1.0", "0.99.99", 1},
		{"v0.1", "0.1", -1},
	}

	for _, c := range cases {
		if got := Compare(c.a, c.b); got != c.want {
			t.Errorf("Compare(%q, %q) = %d, want %d", c.a, c.b, got, c.want)
		}
	}
}

func TestTextThatIsNotAVersionIsRefused(t *testing.T) {
	for _, text := range []string{"", "1.", ".1", "1..2", "1.a", "v1", "1.2-beta", " 1.2", "+1"} {
		if Valid(text) {
			t.Errorf("%q was taken as a version", text)
		}
	}
}

func TestTagAndItsVersion(t *testing.T) {
	if Tag("0.1.3") != "v0.1.3" {
		t.Fatal(Tag("0.1.3"))
	}

	for tag, want := range map[string]string{"v0.1.3": "0.1.3", "v0.1": "0.1"} {
		if got, ok := OfTag(tag); !ok || got != want {
			t.Errorf("OfTag(%q) = %q, %v", tag, got, ok)
		}
	}

	for _, tag := range []string{"0.1.3", "v", "vx", "release-1", "v0.1.3-rc1"} {
		if _, ok := OfTag(tag); ok {
			t.Errorf("OfTag(%q) took a tag that is not a version", tag)
		}
	}
}

func TestBuildIsAWholeNumberFromOne(t *testing.T) {
	if n, err := Build("7"); err != nil || n != 7 {
		t.Fatal(n, err)
	}

	for _, text := range []string{"", "0", "07", "-1", "1.0", "x"} {
		if _, err := Build(text); err == nil {
			t.Errorf("%q was taken as a build number", text)
		}
	}
}
