package ops

import (
	"strings"
	"testing"

	"github.com/gritse/zutto/Tools/release/internal/repo"
)

func TestLoadReadsEverything(t *testing.T) {
	w := newWorld(t)
	s := Load(w.ctx(), w.env)

	if s.Head != head || s.Version != "0.1.4" || len(s.Local) != 1 || !s.Origin.Reached || !s.GitHub.Reached || s.URLErr != "" {
		t.Fatalf("%+v", s)
	}

	if len(s.Releases) != 2 || s.Pages.Relation != repo.Same || !s.Pages.HasFeed || len(s.Pages.Feed.Entries) != 1 || s.Pages.Err != "" {
		t.Fatalf("%+v", s.Pages)
	}

	if len(w.writes()) != 0 {
		t.Fatal(w.writes())
	}
}

func TestOneFailureOfLoadStopsNothingElse(t *testing.T) {
	w := newWorld(t)
	w.f.Fail("git ls-remote github", "fatal: unable to access 'https://github.com/gritse/zutto.git/': Could not resolve host")
	w.f.Fail("gh run list", "HTTP 502")
	s := Load(w.ctx(), w.env)

	if s.GitHub.Reached || !strings.Contains(s.GitHub.Err, "github cannot be reached: fatal: unable to access") {
		t.Fatal(s.GitHub)
	}

	if !s.Origin.Reached || len(s.Releases) != 2 || !strings.Contains(s.RunsErr, "HTTP 502") || s.Version != "0.1.4" {
		t.Fatalf("%+v", s)
	}

	if s.Pages.Err == "" {
		t.Fatal("gh-pages is known without github")
	}
}

func TestAGitHubRemoteThatIsNotTheRepositoryRefusesPushesAndGh(t *testing.T) {
	for _, url := range []string{"https://github.com/someone/zutto.git", "https://example.com/gritse/zutto.git"} {
		w := newWorld(t)
		w.f.Prepend("git remote get-url --push github", ok(url+"\n"))

		s := Load(w.ctx(), w.env)

		if !strings.Contains(s.URLErr, url) || !strings.Contains(s.URLErr, "gritse/zutto") {
			t.Fatal(s.URLErr)
		}

		for name, plan := range map[string]func() error{
			"new tag":  func() error { _, _, err := PlanNewTag(w.ctx(), w.env); return err },
			"push tag": func() error { _, _, err := PlanPushTag(w.ctx(), w.env, "v0.1.3"); return err },
			"workflow": func() error { _, _, err := PlanRunWorkflow(w.ctx(), w.env, "v0.1.3"); return err },
			"promote":  func() error { _, _, err := PlanPromote(w.ctx(), w.env, "v0.1.3"); return err },
			"latest":   func() error { _, _, err := PlanMakeLatest(w.ctx(), w.env, "v0.1.2"); return err },
			"notes":    func() error { _, _, err := PlanNotes(w.ctx(), w.env, "v0.1.3"); return err },
			"delete":   func() error { _, _, err := PlanDeleteTag(w.ctx(), w.env, "v0.1.3"); return err },
			"apply":    func() error { _, err := Prepare(w.ctx(), w.env, "v0.1.2", ""); return err },
		} {
			if err := plan(); err == nil || !strings.Contains(err.Error(), "nothing is pushed") {
				t.Errorf("%s with %s: %v", name, url, err)
			}
		}
	}
}

func TestATrialInsideTheRealCheckoutIsRefused(t *testing.T) {
	w := newWorld(t)
	w.trial()
	w.f.Prepend("git remote get-url github", ok("https://github.com/gritse/zutto.git\n"))

	if s := Load(w.ctx(), w.env); !strings.Contains(s.URLErr, "not example/zutto-trial") {
		t.Fatal(s.URLErr)
	}
}

func TestRemotesThatAreFoldersMustBeFolders(t *testing.T) {
	w := newWorld(t)
	w.env.Settings.LocalRemotes = true

	if s := Load(w.ctx(), w.env); !strings.Contains(s.URLErr, "the remotes are folders") {
		t.Fatal(s.URLErr)
	}

	w = newWorld(t)
	w.env.Settings.LocalRemotes = true

	for _, name := range []string{"origin", "--push origin", "github", "--push github"} {
		w.f.Prepend("git remote get-url "+name, ok("/srv/x.git\n"))
	}

	if s := Load(w.ctx(), w.env); s.URLErr != "" {
		t.Fatal(s.URLErr)
	}
}

func TestEachRelationOfTheTwoGhPages(t *testing.T) {
	cases := []struct {
		origin, github string
		ancestor       string // "origin" when origin's is github's ancestor, "github" the other way
		want           repo.Relation
		base           string
	}{
		{pagesA, pagesA, "", repo.Same, pagesA},
		{"", "", "", repo.None, ""},
		{pagesA, "", "", repo.OnlyOrigin, pagesA},
		{"", pagesB, "", repo.OnlyGitHub, pagesB},
		{pagesA, pagesB, "origin", repo.OriginBehind, pagesB},
		{pagesA, pagesB, "github", repo.GitHubBehind, pagesA},
		{pagesA, pagesB, "", repo.Diverged, ""},
	}

	for _, c := range cases {
		w := newWorld(t)
		set := func(refs map[string]string, sha string) {
			if sha == "" {
				delete(refs, "refs/heads/gh-pages")
			} else {
				refs["refs/heads/gh-pages"] = sha
			}
		}

		set(w.origin, c.origin)
		set(w.github, c.github)

		switch c.ancestor {
		case "origin":
			w.f.Prepend("git merge-base --is-ancestor "+pagesA+" "+pagesB, ok(""))
		case "github":
			w.f.Prepend("git merge-base --is-ancestor "+pagesB+" "+pagesA, ok(""))
		}

		s := Load(w.ctx(), w.env)

		if s.Pages.Relation != c.want || s.Pages.Base() != c.base || s.Pages.Err != "" {
			t.Errorf("%v: got %v base %q err %q", c.want, s.Pages.Relation, s.Pages.Base(), s.Pages.Err)
		}

		fetches := len(w.f.Called("git fetch"))

		if want := btoi(c.origin != "") + btoi(c.github != ""); fetches != want {
			t.Errorf("%v: %d fetches", c.want, fetches)
		}
	}
}

func btoi(b bool) int {
	if b {
		return 1
	}

	return 0
}

func TestTheCacheThatIsNotThereIsMade(t *testing.T) {
	w := newWorld(t)
	Load(w.ctx(), w.env)

	if len(w.f.Called("git init")) != 1 {
		t.Fatal(strs(w.f.Calls()))
	}

	Load(w.ctx(), w.env)

	if len(w.f.Called("git init")) != 1 {
		t.Fatal("made twice")
	}
}
