package ops

import (
	"context"
	"strings"

	"github.com/gritse/zutto/Tools/release/internal/run"
)

// push is one remote's push, and how to ask the remote whether it has what was
// pushed when the push says it failed.
type push struct {
	remote  string
	command run.Command
	check   func(ctx context.Context) (Outcome, string)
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

		step := env.begin("Push to %s", p.remote)
		result, err := env.run(ctx, p.command)

		if err != nil {
			outcomes = append(outcomes, RemoteOutcome{Remote: p.remote, Outcome: NotKnown, Detail: "interrupted during the push"})
			stopped, stop = true, step.fail(err)

			continue
		}

		if result.OK() {
			step.done("")
			outcomes = append(outcomes, RemoteOutcome{Remote: p.remote, Outcome: HasIt})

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
		case HasIt:
			step.done("the push said it failed, but " + p.remote + " has it")
			outcomes = append(outcomes, RemoteOutcome{Remote: p.remote, Outcome: HasIt, Detail: "the push said it failed (" + said + "), but " + p.remote + " has it"})
		case DoesNotHaveIt:
			text := p.remote + " refused the push"

			if said != "" {
				text += ": " + said
			}

			outcomes = append(outcomes, RemoteOutcome{Remote: p.remote, Outcome: DoesNotHaveIt, Detail: strings.TrimSpace(said + " " + detail)})
			stopped, stop = true, step.fail(failf("%s", text))
		default:
			text := "the push to " + p.remote + " failed (" + said + "), and " + p.remote + " cannot be asked whether it took it"

			outcomes = append(outcomes, RemoteOutcome{Remote: p.remote, Outcome: NotKnown, Detail: strings.TrimSpace(said + "; " + detail)})
			stopped, stop = true, step.fail(failf("%s", text))
		}
	}

	return outcomes, stop
}
