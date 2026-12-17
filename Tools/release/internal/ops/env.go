// Package ops is the tool's actions. An action that changes something has two
// halves: Plan… reads and checks and changes nothing, and lists every command that
// writes, exactly as it will run; Do… runs that list. The screen asks about the plan,
// and a dry run stops there.
package ops

import (
	"context"
	"errors"
	"fmt"
	"os"
	"strings"
	"time"

	"github.com/gritse/zutto/Tools/release/internal/repo"
	"github.com/gritse/zutto/Tools/release/internal/run"
	"github.com/gritse/zutto/Tools/release/internal/settings"
)

// Env is what an action works with.
type Env struct {
	Runner     run.Runner
	Settings   settings.Settings
	Repository string // the checkout
	Cache      string // the gh-pages checkout
	Home       string
	SparkleBin string // --sparkle-bin
	Getenv     func(string) string
	Now        func() time.Time
	Step       func(Step) // progress: a step began, ended, failed
	DryRun     bool
	Temp       string // where an action's work folder is made; "" is the system's
}

// StepState is where a step is.
type StepState int

const (
	Running StepState = iota
	Done
	Failed
)

// Step is one line of the progress panel.
type Step struct {
	Title  string
	State  StepState
	Detail string // what the failing program said, or what the step found
}

// Failure is what stops an action, in words for the maintainer.
type Failure struct{ Text string }

func (f Failure) Error() string { return f.Text }

func failf(format string, arguments ...any) error {
	return Failure{Text: fmt.Sprintf(format, arguments...)}
}

// errInterrupted is an action stopped by the maintainer.
var errInterrupted = errors.New("interrupted")

// Interrupted says whether an error is an action stopped by the maintainer.
func Interrupted(err error) bool {
	return errors.Is(err, errInterrupted)
}

func (e Env) getenv(name string) string {
	if e.Getenv == nil {
		return os.Getenv(name)
	}

	return e.Getenv(name)
}

func (e Env) now() time.Time {
	if e.Now == nil {
		return time.Now()
	}

	return e.Now()
}

func (e Env) emit(step Step) {
	if e.Step != nil {
		e.Step(step)
	}
}

// stepper is a step that runs.
type stepper struct {
	env   Env
	title string
}

func (e Env) begin(format string, arguments ...any) stepper {
	s := stepper{env: e, title: fmt.Sprintf(format, arguments...)}
	e.emit(Step{Title: s.title, State: Running})

	return s
}

func (s stepper) done(detail string) {
	s.env.emit(Step{Title: s.title, State: Done, Detail: detail})
}

// fail ends the step with an error, and hands the error back.
func (s stepper) fail(err error) error {
	detail := err.Error()

	if Interrupted(err) {
		detail = "interrupted"
	}

	s.env.emit(Step{Title: s.title, State: Failed, Detail: detail})

	return err
}

// run runs a command; a stopped context is errInterrupted.
func (e Env) run(ctx context.Context, command run.Command) (run.Result, error) {
	result := e.Runner.Run(ctx, command)

	if ctx.Err() != nil {
		return result, errInterrupted
	}

	return result, nil
}

// must runs a command that must succeed: a failure is said with the program's
// own first line.
func (e Env) must(ctx context.Context, command run.Command, failure string, arguments ...any) (run.Result, error) {
	result, err := e.run(ctx, command)

	if err != nil {
		return result, err
	}

	if !result.OK() {
		text := fmt.Sprintf(failure, arguments...)

		if line := result.FirstLine(); line != "" {
			text += ": " + line
		}

		return result, Failure{Text: text}
	}

	return result, nil
}

// workFolder makes the folder an action works in.
func (e Env) workFolder() (string, error) {
	folder, err := os.MkdirTemp(e.Temp, "zutto-release-")

	if err != nil {
		return "", failf("a work folder cannot be made: %v", err)
	}

	return folder, nil
}

// git is `git -C <checkout> …`.
func (e Env) git(arguments ...string) run.Command {
	return repo.Git(e.Repository, arguments...)
}

func firstLine(text string) string {
	for _, line := range strings.Split(text, "\n") {
		if line = strings.TrimSpace(line); line != "" {
			return line
		}
	}

	return ""
}
