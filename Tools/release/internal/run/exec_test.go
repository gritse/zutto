package run

import (
	"context"
	"os/exec"
	"strings"
	"testing"
	"time"
)

func TestAProgramWhoseOutputIsReadHasNoTerminal(t *testing.T) {
	result := Exec{}.Run(context.Background(), Command{Argv: []string{"tty"}})

	if result.OK() || !strings.Contains(result.Out, "not a tty") {
		t.Fatalf("%+v", result)
	}
}

func TestItsEnvironmentAsksNoQuestion(t *testing.T) {
	result := Exec{}.Run(context.Background(), Command{Argv: []string{"env"}, Env: []string{"EXTRA=1"}})

	for _, want := range []string{"GIT_TERMINAL_PROMPT=0", "GH_PROMPT_DISABLED=1", "NO_COLOR=1", "EXTRA=1"} {
		if !strings.Contains(result.Out, want+"\n") {
			t.Errorf("no %s", want)
		}
	}
}

func TestAStoppedContextKillsTheProgram(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	time.AfterFunc(100*time.Millisecond, cancel)
	started := time.Now()
	result := Exec{}.Run(ctx, Command{Argv: []string{"sleep", "30"}})

	if result.Status != -1 || time.Since(started) > 10*time.Second || !strings.Contains(result.Err, "it was stopped") {
		t.Fatalf("%+v after %v", result, time.Since(started))
	}
}

func TestATimeoutStopsTheProgram(t *testing.T) {
	result := Exec{}.Run(context.Background(), Command{Argv: []string{"sleep", "30"}, Timeout: 100 * time.Millisecond})

	if result.Status != -1 || !strings.Contains(result.Err, "took too long") {
		t.Fatalf("%+v", result)
	}
}

func TestAMissingProgramIs127WithTheReason(t *testing.T) {
	result := Exec{}.Run(context.Background(), Command{Argv: []string{"/no/such/program"}})

	if result.Status != 127 || !strings.Contains(result.Err, "/no/such/program") {
		t.Fatalf("%+v", result)
	}
}

func TestBothOutputsAndTheStatusComeBack(t *testing.T) {
	result := Exec{}.Run(context.Background(), Command{Argv: []string{"git", "no-such-command"}})

	if result.Status != 1 || !strings.Contains(result.Err, "no-such-command") || result.FirstLine() == "" {
		t.Fatalf("%+v", result)
	}
}

func TestATerminalCommandIsLent(t *testing.T) {
	lent := ""
	result := Exec{Lend: func(cmd *exec.Cmd) error { lent = cmd.Path; return nil }}.Run(context.Background(), Command{Argv: []string{"true"}, Terminal: true})

	if !result.OK() || !strings.HasSuffix(lent, "true") {
		t.Fatalf("%+v %q", result, lent)
	}
}

func TestNameAndString(t *testing.T) {
	c := Command{Argv: []string{"git", "-C", "/a b", "push", "--quiet", "origin", "x"}}

	if c.Name() != "git push" || c.String() != "git -C '/a b' push --quiet origin x" {
		t.Fatal(c.Name(), c.String())
	}

	if (Command{Argv: []string{"/s/sign_update", "--account", "zutto", "-p", "z"}}).Name() != "sign_update" {
		t.Fatal("a path's base name")
	}
}
