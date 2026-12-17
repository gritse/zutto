package settings

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func write(t *testing.T, text string) string {
	t.Helper()

	path := filepath.Join(t.TempDir(), "settings.json")

	if err := os.WriteFile(path, []byte(text), 0o600); err != nil {
		t.Fatal(err)
	}

	return path
}

func TestProductionIsZuttosAndHasNoKeyFile(t *testing.T) {
	s := Production()

	if s.Repository != "gritse/zutto" || s.Feed != "https://gritse.github.io/zutto/appcast.xml" || s.Branch != "main" ||
		s.Workflow != "release.yml" || s.Team != "2QN8MRJ9Q8" || s.Account != "zutto" || s.AppFeed != s.Feed {
		t.Fatalf("%+v", s)
	}

	if s.KeyFile != "" || s.Trial || s.LocalRemotes || s.AppPublicKey != "" {
		t.Fatalf("a release has a knob: %+v", s)
	}
}

func TestATrialHasItsDefaults(t *testing.T) {
	path := write(t, `{"repository": "example/zutto-trial", "feed": "https://example.github.io/zutto-trial/appcast.xml", "key_file": "key.txt"}`)
	s, err := Load(path)

	if err != nil {
		t.Fatal(err)
	}

	if s.Branch != "main" || s.Workflow != "release.yml" || s.AppFeed != s.Feed || s.AppPublicKey != "" || s.LocalRemotes {
		t.Fatalf("%+v", s)
	}

	if !s.Trial || s.Account != "" || s.KeyFile != filepath.Join(filepath.Dir(path), "key.txt") || s.Team != "2QN8MRJ9Q8" {
		t.Fatalf("%+v", s)
	}
}

func TestATrialSaysWhatTheAppIsExpectedToSay(t *testing.T) {
	path := write(t, `{"repository": "example/zutto-trial", "feed": "https://example.github.io/zutto-trial/appcast.xml",
		"branch": "master", "workflow": "stub.yml", "key_file": "/k", "app_feed": "https://gritse.github.io/zutto/appcast.xml",
		"app_public_key": "abc=", "local_remotes": true}`)
	s, err := Load(path)

	if err != nil {
		t.Fatal(err)
	}

	if s.Branch != "master" || s.Workflow != "stub.yml" || s.AppFeed != ZuttoFeed || s.AppPublicKey != "abc=" || !s.LocalRemotes || s.KeyFile != "/k" {
		t.Fatalf("%+v", s)
	}

	if s.SignerWorkflow() != "example/zutto-trial/.github/workflows/stub.yml" {
		t.Fatal(s.SignerWorkflow())
	}
}

func TestZuttosRepositoryIsRefused(t *testing.T) {
	for _, repository := range []string{"gritse/zutto", "Gritse/Zutto", "gritse/zutto.git"} {
		_, err := Load(write(t, `{"repository": "`+repository+`", "feed": "https://example.github.io/t/appcast.xml", "key_file": "/k"}`))

		if err == nil || !strings.Contains(err.Error(), "Zutto's own repository") {
			t.Errorf("%s: %v", repository, err)
		}
	}
}

func TestZuttosFeedIsRefused(t *testing.T) {
	for _, feed := range []string{ZuttoFeed, "https://GRITSE.github.io/zutto/appcast.xml", "https://gritse.github.io/zutto/beta.xml", "http://gritse.github.io/zutto/appcast.xml"} {
		_, err := Load(write(t, `{"repository": "example/t", "feed": "`+feed+`", "key_file": "/k"}`))

		if err == nil || !strings.Contains(err.Error(), "Zutto's own feed") {
			t.Errorf("%s: %v", feed, err)
		}
	}
}

func TestATrialWithoutAKeyFileIsRefused(t *testing.T) {
	_, err := Load(write(t, `{"repository": "example/t", "feed": "https://example.github.io/t/appcast.xml"}`))

	if err == nil || !strings.Contains(err.Error(), "key_file") {
		t.Fatal(err)
	}
}

func TestUnknownKeysAreRefused(t *testing.T) {
	for _, extra := range []string{`"skip_attestation": true`, `"team": "OTHER"`, `"account": "zutto"`} {
		_, err := Load(write(t, `{"repository": "example/t", "feed": "https://example.github.io/t/appcast.xml", "key_file": "/k", `+extra+`}`))

		if err == nil || !strings.Contains(err.Error(), "unknown field") {
			t.Errorf("%s: %v", extra, err)
		}
	}
}

func TestMissingRepositoryOrFeedIsRefused(t *testing.T) {
	for _, text := range []string{`{"feed": "https://e/x.xml", "key_file": "/k"}`, `{"repository": "a/b", "key_file": "/k"}`, `{"repository": "a b", "feed": "x", "key_file": "/k"}`, `not json`} {
		if _, err := Load(write(t, text)); err == nil {
			t.Errorf("%s was taken", text)
		}
	}
}

func TestATrialsCacheIsItsOwn(t *testing.T) {
	trial := Settings{Repository: "example/zutto-trial", Trial: true}

	if got := trial.Cache("/c"); got != "/c/trial/example-zutto-trial/gh-pages" {
		t.Fatal(got)
	}

	if got := Production().Cache("/c"); got != "/c/gh-pages" {
		t.Fatal(got)
	}
}

func TestNamesOfTheArchive(t *testing.T) {
	s := Production()

	if s.ArchiveName("0.1.3") != "Zutto-0.1.3.zip" || s.ArchiveURL("0.1.3") != "https://github.com/gritse/zutto/releases/download/v0.1.3/Zutto-0.1.3.zip" {
		t.Fatal(s.ArchiveURL("0.1.3"))
	}
}
