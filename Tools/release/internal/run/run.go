// Package run is the tool's one way to start a program: a Command is an argument
// list, never a shell string, and a Runner runs it. Tests hand the tool a fake
// Runner; a dry run wraps the real one in ReadOnly.
package run

import (
	"context"
	"strings"
	"time"
)

// DefaultTimeout bounds a command that names no timeout of its own. A download of
// a release's archive is the longest the tool waits for.
const DefaultTimeout = 15 * time.Minute

// Command is one program to run.
type Command struct {
	Argv     []string      // the program and its arguments; never a shell string
	Dir      string        // the folder it runs in; "" is the tool's
	Env      []string      // added to the environment, "KEY=value"
	Terminal bool          // lend it the terminal (signing, the editor); its output is not captured
	Writes   bool          // it changes something outside the tool's own folders
	Timeout  time.Duration // 0 is DefaultTimeout
}

// Result is how a program ended.
type Result struct {
	Status int // the exit status; 127 when the program cannot be started, -1 when it was stopped
	Out    string
	Err    string
}

// OK says whether the program ended with status 0.
func (r Result) OK() bool { return r.Status == 0 }

// FirstLine is the first line of what the program said on stderr, or on stdout when
// stderr is empty: what a step shows of a failure.
func (r Result) FirstLine() string {
	for _, text := range []string{r.Err, r.Out} {
		for _, line := range strings.Split(text, "\n") {
			if line = strings.TrimSpace(line); line != "" {
				return line
			}
		}
	}

	return ""
}

// Runner runs commands and finds programs.
type Runner interface {
	Run(ctx context.Context, command Command) Result
	Which(name string) (string, bool)
}

// String is the command as the confirm screen shows it: each argument as it is,
// quoted only when it has a space or is empty, so that it reads as an argument list.
func (c Command) String() string {
	parts := make([]string, len(c.Argv))

	for index, argument := range c.Argv {
		if argument == "" || strings.ContainsAny(argument, " \t\n\"'") {
			parts[index] = quote(argument)
		} else {
			parts[index] = argument
		}
	}

	return strings.Join(parts, " ")
}

func quote(text string) string {
	return "'" + strings.ReplaceAll(text, "'", `'\''`) + "'"
}

// Name is the command's name for tests and steps: the program's base name and its
// first words that are not options or paths, as "git push" or "gh release edit".
func (c Command) Name() string {
	if len(c.Argv) == 0 {
		return ""
	}

	program := c.Argv[0]

	if slash := strings.LastIndex(program, "/"); slash >= 0 {
		program = program[slash+1:]
	}

	words := []string{program}
	skip := false

	for _, argument := range c.Argv[1:] {
		if skip {
			skip = false

			continue
		}

		if argument == "-C" && program == "git" {
			skip = true

			continue
		}

		if strings.HasPrefix(argument, "-") || strings.Contains(argument, "/") || len(words) == 3 {
			break
		}

		words = append(words, argument)
	}

	return strings.Join(words, " ")
}
