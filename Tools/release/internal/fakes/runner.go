// Package fakes is what the tests run the tool against: a fake runner that answers
// from a table, the played programs, and the playground (two bare repositories and
// a checkout).
package fakes

import (
	"context"
	"path/filepath"
	"strings"
	"sync"
	"testing"

	"github.com/gritse/zutto/Tools/release/internal/run"
)

// Rule answers the commands that match its pattern.
//
// A pattern is the program's base name and then words that must each be among the
// arguments, in order: "git push origin", "sign_update -p", "codesign -dv".
type Rule struct {
	Pattern string
	Result  run.Result
	Do      func(command run.Command) run.Result // when set, answers in place of Result
	Times   int                                  // how many calls it answers; 0 is every one
	used    int
}

// FakeRunner records every command and answers from its rules, the first that
// matches, in the order they were added; a command no rule matches succeeds with no
// output. It fails the test when a command is a shell.
type FakeRunner struct {
	T       testing.TB
	mu      sync.Mutex
	calls   []run.Command
	rules   []*Rule
	Missing map[string]bool // programs Which does not find

	// CancelAt cancels the context with Cancel when a command matches it, before
	// the command is answered: the interrupt tests.
	CancelAt string
	Cancel   context.CancelFunc
}

// NewRunner is a FakeRunner for a test.
func NewRunner(t testing.TB) *FakeRunner {
	return &FakeRunner{T: t, Missing: map[string]bool{}}
}

// On adds a rule that answers with a result.
func (f *FakeRunner) On(pattern string, result run.Result) *FakeRunner {
	f.mu.Lock()
	defer f.mu.Unlock()

	f.rules = append(f.rules, &Rule{Pattern: pattern, Result: result})

	return f
}

// Once adds a rule that answers one call.
func (f *FakeRunner) Once(pattern string, result run.Result) *FakeRunner {
	f.mu.Lock()
	defer f.mu.Unlock()

	f.rules = append(f.rules, &Rule{Pattern: pattern, Result: result, Times: 1})

	return f
}

// Answer adds a rule that answers with a function.
func (f *FakeRunner) Answer(pattern string, do func(command run.Command) run.Result) *FakeRunner {
	f.mu.Lock()
	defer f.mu.Unlock()

	f.rules = append(f.rules, &Rule{Pattern: pattern, Do: do})

	return f
}

// Prepend adds a rule that is asked before every other.
func (f *FakeRunner) Prepend(pattern string, result run.Result) *FakeRunner {
	f.mu.Lock()
	defer f.mu.Unlock()

	f.rules = append([]*Rule{{Pattern: pattern, Result: result}}, f.rules...)

	return f
}

// Fail makes the commands of a pattern fail with a message, before every other rule.
func (f *FakeRunner) Fail(pattern, message string) *FakeRunner {
	return f.Prepend(pattern, run.Result{Status: 1, Err: message + "\n"})
}

func (f *FakeRunner) Run(ctx context.Context, command run.Command) run.Result {
	f.mu.Lock()

	if len(command.Argv) == 0 {
		f.T.Errorf("a command without a program")
	} else if base := filepath.Base(command.Argv[0]); base == "sh" || base == "bash" || base == "zsh" {
		f.T.Errorf("a command through a shell: %v", command.Argv)
	}

	f.calls = append(f.calls, command)

	if f.CancelAt != "" && Matches(command, f.CancelAt) && f.Cancel != nil {
		f.Cancel()
	}

	var rule *Rule

	for _, candidate := range f.rules {
		if (candidate.Times == 0 || candidate.used < candidate.Times) && Matches(command, candidate.Pattern) {
			rule = candidate
			rule.used++

			break
		}
	}

	f.mu.Unlock()

	if ctx.Err() != nil {
		return run.Result{Status: -1, Err: command.Argv[0] + ": it was stopped\n"}
	}

	if rule == nil {
		return run.Result{}
	}

	if rule.Do != nil {
		return rule.Do(command)
	}

	return rule.Result
}

func (f *FakeRunner) Which(name string) (string, bool) {
	f.mu.Lock()
	defer f.mu.Unlock()

	if f.Missing[name] {
		return "", false
	}

	return "/usr/bin/" + name, true
}

// Calls is every command run so far.
func (f *FakeRunner) Calls() []run.Command {
	f.mu.Lock()
	defer f.mu.Unlock()

	return append([]run.Command(nil), f.calls...)
}

// Called is the commands that match a pattern.
func (f *FakeRunner) Called(pattern string) []run.Command {
	var found []run.Command

	for _, command := range f.Calls() {
		if Matches(command, pattern) {
			found = append(found, command)
		}
	}

	return found
}

// Writes is the commands run that write.
func (f *FakeRunner) Writes() []run.Command {
	var found []run.Command

	for _, command := range f.Calls() {
		if command.Writes {
			found = append(found, command)
		}
	}

	return found
}

// Index is where the first command of a pattern was run, or -1.
func (f *FakeRunner) Index(pattern string) int {
	for index, command := range f.Calls() {
		if Matches(command, pattern) {
			return index
		}
	}

	return -1
}

// LastIndex is where the last command of a pattern was run, or -1.
func (f *FakeRunner) LastIndex(pattern string) int {
	last := -1

	for index, command := range f.Calls() {
		if Matches(command, pattern) {
			last = index
		}
	}

	return last
}

// Matches says whether a command matches a pattern.
func Matches(command run.Command, pattern string) bool {
	words := strings.Fields(pattern)

	if len(words) == 0 || len(command.Argv) == 0 || filepath.Base(command.Argv[0]) != words[0] {
		return false
	}

	at := 1

	for _, word := range words[1:] {
		found := false

		for at < len(command.Argv) {
			argument := command.Argv[at]
			at++

			if argument == word {
				found = true

				break
			}
		}

		if !found {
			return false
		}
	}

	return true
}
