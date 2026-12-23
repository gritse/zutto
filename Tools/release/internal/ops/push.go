package ops

import (
	"context"
	"strings"

	"github.com/gritse/zutto/Tools/release/internal/run"
)

// push is one remote's push, and how to ask the remote whether it has what was
// pushed when the push says it failed. A push that deletes is one whose outcome is
// Gone.
type push struct {
	remote  string
	command run.Command
	wanted  Outcome // HasIt, or Gone
	check   func(ctx context.Context) (Outcome, string)
}

func (p push) title() string {
	if p.wanted == Gone {
		return "Delete from " + p.remote
	}

	return "Push to " + p.remote
}

// pushAll pushes to each remote in order and stops at the first that does not take
// it. A push that says it failed is checked first: the connection may have broken
// after the remote took it. The remotes after a failure are not tried.
func pushAll(ctx context.Context, env Env, pushes []push) ([]RemoteOutcome, error) {
	outcomes := make([]RemoteOutcome, 0, len(pushes))
	stopped := false
	var stop error

	for _, p := range pushes {
		if stopped {
			outcomes = append(outcomes, RemoteOutcome{Remote: p.remote, Outcome: NotTried})

			continue
		}

		step := env.begin("%s", p.title())
		result, err := env.run(ctx, p.command)

		if err != nil {
			outcomes = append(outcomes, RemoteOutcome{Remote: p.remote, Outcome: NotKnown, Detail: "interrupted during the push"})
			stopped, stop = true, step.fail(err)

			continue
		}

		if result.OK() {
			step.done("")
			outcomes = append(outcomes, RemoteOutcome{Remote: p.remote, Outcome: p.wanted})

			continue
		}

		said := result.FirstLine()
		outcome, detail := p.check(ctx)

		if ctx.Err() != nil {
			outcomes = append(outcomes, RemoteOutcome{Remote: p.remote, Outcome: NotKnown, Detail: "interrupted while asking"})
			stopped, stop = true, step.fail(errInterrupted)

			continue
		}

		switch outcome {
		case p.wanted:
			has := p.remote + " " + p.wanted.String()
			step.done("the push said it failed, but " + has)
			outcomes = append(outcomes, RemoteOutcome{Remote: p.remote, Outcome: p.wanted, Detail: "the push said it failed (" + said + "), but " + has})
		case DoesNotHaveIt, StillHasIt:
			text := p.remote + " refused the push"

			if said != "" {
				text += ": " + said
			}

			outcomes = append(outcomes, RemoteOutcome{Remote: p.remote, Outcome: outcome, Detail: strings.TrimSpace(said + " " + detail)})
			stopped, stop = true, step.fail(failf("%s", text))
		default:
			text := "the push to " + p.remote + " failed (" + said + "), and " + p.remote + " cannot be asked whether it took it"

			outcomes = append(outcomes, RemoteOutcome{Remote: p.remote, Outcome: NotKnown, Detail: strings.TrimSpace(said + "; " + detail)})
			stopped, stop = true, step.fail(failf("%s", text))
		}
	}

	return outcomes, stop
}
