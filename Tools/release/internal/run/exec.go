package run

import (
	"bytes"
	"context"
	"errors"
	"os"
	"os/exec"
	"syscall"
	"time"
)

// quiet is added to the environment of every program whose output is read: none of
// them may ask a question or colour what it prints.
var quiet = []string{
	"GIT_TERMINAL_PROMPT=0",
	"GH_PROMPT_DISABLED=1",
	"GH_NO_UPDATE_NOTIFIER=1",
	"NO_COLOR=1",
}

// Exec runs real programs.
//
// A command without Terminal runs in a session of its own (no controlling terminal),
// with no input and both outputs captured: ssh or git cannot ask for a password and
// fail with their own message instead of writing over the screen. A command with
// Terminal is handed to Lend, which gives it the terminal and waits for it (the
// screen sets Lend; without one it inherits the tool's own input and output).
type Exec struct {
	Lend func(command *exec.Cmd) error
}

func (e Exec) Which(name string) (string, bool) {
	path, err := exec.LookPath(name)

	return path, err == nil
}

func (e Exec) Run(ctx context.Context, command Command) Result {
	if len(command.Argv) == 0 {
		return Result{Status: 127, Err: "no program to run\n"}
	}

	timeout := command.Timeout

	if timeout == 0 {
		timeout = DefaultTimeout
	}

	ctx, cancel := context.WithTimeout(ctx, timeout)
	defer cancel()

	if command.Terminal {
		return e.lend(ctx, command)
	}

	cmd := exec.CommandContext(ctx, command.Argv[0], command.Argv[1:]...)
	cmd.Dir = command.Dir
	cmd.Env = append(append(os.Environ(), quiet...), command.Env...)
	cmd.SysProcAttr = &syscall.SysProcAttr{Setsid: true}
	cmd.Cancel = func() error {
		// The child leads a process group of its own: what it started goes with it.
		return syscall.Kill(-cmd.Process.Pid, syscall.SIGKILL)
	}
	cmd.WaitDelay = 5 * time.Second

	var out, errOut bytes.Buffer

	cmd.Stdout = &out
	cmd.Stderr = &errOut

	err := cmd.Run()

	return result(ctx, command, err, out.String(), errOut.String())
}

func (e Exec) lend(ctx context.Context, command Command) Result {
	cmd := exec.CommandContext(ctx, command.Argv[0], command.Argv[1:]...)
	cmd.Dir = command.Dir
	cmd.Env = append(os.Environ(), command.Env...)

	var err error

	if e.Lend != nil {
		err = e.Lend(cmd)
	} else {
		cmd.Stdin = os.Stdin
		cmd.Stdout = os.Stdout
		cmd.Stderr = os.Stderr
		err = cmd.Run()
	}

	return result(ctx, command, err, "", "")
}

func result(ctx context.Context, command Command, err error, out, errOut string) Result {
	if err == nil {
		return Result{Status: 0, Out: out, Err: errOut}
	}

	var exit *exec.ExitError

	if ctx.Err() != nil {
		reason := "it was stopped"

		if errors.Is(ctx.Err(), context.DeadlineExceeded) {
			reason = "it took too long and was stopped"
		}

		return Result{Status: -1, Out: out, Err: errOut + command.Argv[0] + ": " + reason + "\n"}
	}

	if errors.As(err, &exit) {
		status := exit.ExitCode()

		if status < 0 {
			status = -1
		}

		return Result{Status: status, Out: out, Err: errOut}
	}

	return Result{Status: 127, Out: out, Err: errOut + command.Argv[0] + ": " + err.Error() + "\n"}
}
