package fakes

import (
	"context"
	"testing"

	"github.com/gritse/zutto/Tools/release/internal/run"
)

func TestPatternsAreTheProgramAndWordsInOrder(t *testing.T) {
	push := run.Command{Argv: []string{"git", "-C", "/r", "push", "--quiet", "origin", "refs/tags/v1:refs/tags/v1"}}

	for pattern, want := range map[string]bool{"git push": true, "git push origin": true, "git origin push": false, "git push github": false, "gh push": false, "git": true} {
		if Matches(push, pattern) != want {
			t.Errorf("%q: %v", pattern, !want)
		}
	}

	if !Matches(run.Command{Argv: []string{"/s/sign_update", "--account", "zutto", "-p", "/z"}}, "sign_update -p") {
		t.Fatal("a program is matched by its base name")
	}
}

func TestTheFirstRuleThatMatchesAnswersAndOnceAnswersOnce(t *testing.T) {
	f := NewRunner(t)
	f.Once("git push", run.Result{Status: 1, Err: "refused"}).On("git", run.Result{Out: "ok"})
	push := run.Command{Argv: []string{"git", "push"}}

	if got := f.Run(context.Background(), push); got.Status != 1 {
		t.Fatal(got)
	}

	if got := f.Run(context.Background(), push); got.Out != "ok" {
		t.Fatal(got)
	}

	if len(f.Called("git push")) != 2 {
		t.Fatal(f.Calls())
	}
}

func TestTheRealExecRunsAnArgumentListWithoutATerminal(t *testing.T) {
	result := run.Exec{}.Run(context.Background(), run.Command{Argv: []string{"git", "--version"}})

	if result.Status != 0 || result.Out == "" {
		t.Fatal(result)
	}

	missing := run.Exec{}.Run(context.Background(), run.Command{Argv: []string{"/no/such/program"}})

	if missing.Status != 127 || missing.Err == "" {
		t.Fatal(missing)
	}

	failed := run.Exec{}.Run(context.Background(), run.Command{Argv: []string{"git", "no-such-command"}})

	if failed.Status == 0 || failed.Err == "" {
		t.Fatal(failed)
	}
}

func TestReadOnlyPassesNoCommandThatWrites(t *testing.T) {
	f := NewRunner(t)
	readOnly := run.ReadOnly{Inner: f}

	got := readOnly.Run(context.Background(), run.Command{Argv: []string{"git", "push"}, Writes: true})

	if got.Status != 1 || len(f.Calls()) != 0 {
		t.Fatal(got, f.Calls())
	}

	readOnly.Run(context.Background(), run.Command{Argv: []string{"git", "ls-remote"}})

	if len(f.Calls()) != 1 {
		t.Fatal(f.Calls())
	}
}
