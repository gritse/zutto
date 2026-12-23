package ops

import (
	"fmt"
	"strings"

	"github.com/gritse/zutto/Tools/release/internal/run"
)

// Plan is what an action would change: every command that writes, in order,
// exactly as it will run, and what the maintainer should know before saying yes.
type Plan struct {
	Title    string
	Commands []run.Command
	Notes    []string
	Preview  string // text to read with it, as the merged notes of a release
}

// Stage is how far an action went.
type Stage int

const (
	Before     Stage = iota // nothing was published
	Publishing              // a push was under way
	Published               // everything was pushed
)

// Outcome is what a remote has after a push.
type Outcome int

const (
	HasIt Outcome = iota
	DoesNotHaveIt
	NotKnown
	NotTried
	Gone // a deletion: the remote has it no more
	StillHasIt
)

func (o Outcome) String() string {
	return [...]string{"has it", "does not have it", "could not be asked", "not tried", "does not have it any more", "still has it"}[o]
}

// Good says whether the remote took what was pushed.
func (o Outcome) Good() bool {
	return o == HasIt || o == Gone
}

// RemoteOutcome is one remote's part of a push.
type RemoteOutcome struct {
	Remote  string
	Outcome Outcome
	Detail  string
}

// Report is what an action did, in words.
type Report struct {
	Title       string
	Done        bool // everything planned was done
	Stage       Stage
	Lines       []string
	Remotes     []RemoteOutcome
	Failure     string
	Interrupted bool
}

func (r *Report) say(format string, arguments ...any) {
	r.Lines = append(r.Lines, fmt.Sprintf(format, arguments...))
}

// fail ends the report with an error.
func (r *Report) fail(err error, stage Stage, remedy string) {
	r.Stage = stage

	if Interrupted(err) {
		r.Interrupted = true
		r.Failure = interruptedText(stage, remedy)

		return
	}

	r.Failure = err.Error()
}

func interruptedText(stage Stage, remedy string) string {
	switch stage {
	case Publishing:
		return "Interrupted while pushing: the push may have gone through. Refresh (r) to see what each remote has; " + remedy + "."
	case Published:
		return "Interrupted after it was published: the rest may not be done. Refresh (r) to see what is there."
	}

	return "Interrupted: nothing was published."
}

// Text is the report as lines, for test-feed and the tests.
func (r Report) Text() string {
	var b strings.Builder

	for _, line := range r.Lines {
		b.WriteString(line + "\n")
	}

	for _, remote := range r.Remotes {
		b.WriteString(remote.Remote + ": " + remote.Outcome.String())

		if remote.Detail != "" {
			b.WriteString(" (" + remote.Detail + ")")
		}

		b.WriteString("\n")
	}

	if r.Failure != "" {
		b.WriteString(r.Failure + "\n")
	}

	return b.String()
}
