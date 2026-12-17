package run

import "context"

// ReadOnly is the dry run's runner: a command that writes is not passed on and
// comes back as failed with "dry run". It is a second lock: a dry run's actions stop
// at their plan and never ask it to run one.
type ReadOnly struct {
	Inner Runner
}

func (r ReadOnly) Run(ctx context.Context, command Command) Result {
	if command.Writes {
		return Result{Status: 1, Err: "dry run: " + command.String() + " was not run\n"}
	}

	return r.Inner.Run(ctx, command)
}

func (r ReadOnly) Which(name string) (string, bool) {
	return r.Inner.Which(name)
}
