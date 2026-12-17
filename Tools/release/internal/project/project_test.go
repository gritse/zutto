package project

import (
	"strings"
	"testing"
)

func TestOneMarketingVersion(t *testing.T) {
	text := "{\n  \"buildSettings\": {\n    \"CURRENT_PROJECT_VERSION\": \"7\",\n    \"MARKETING_VERSION\": \"0.1.3\",\n  }\n}\n"

	if got, err := MarketingVersion(text); err != nil || got != "0.1.3" {
		t.Fatal(got, err)
	}
}

func TestTheSameValueTwiceIsOne(t *testing.T) {
	text := `"MARKETING_VERSION": "0.1.3", "MARKETING_VERSION[config=Debug]": "0.1.3"`

	if got, err := MarketingVersion(text); err != nil || got != "0.1.3" {
		t.Fatal(got, err)
	}
}

func TestNoneIsSaid(t *testing.T) {
	if _, err := MarketingVersion(`"CURRENT_PROJECT_VERSION": "7"`); err == nil || !strings.Contains(err.Error(), "no MARKETING_VERSION") {
		t.Fatal(err)
	}
}

func TestTwoDifferentAreSaidWithBoth(t *testing.T) {
	_, err := MarketingVersion(`"MARKETING_VERSION": "0.1.3", "MARKETING_VERSION[config=Release]": "0.1.4"`)

	if err == nil || !strings.Contains(err.Error(), "0.1.3 and 0.1.4") {
		t.Fatal(err)
	}
}

func TestOneThatIsNotAVersionIsRefused(t *testing.T) {
	if _, err := MarketingVersion(`"MARKETING_VERSION": "$(VERSION)"`); err == nil {
		t.Fatal("taken")
	}
}
