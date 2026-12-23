package tui

import (
	"context"
	"os/exec"
	"sync"

	tea "charm.land/bubbletea/v2"

	"github.com/gritse/zutto/Tools/release/internal/board"
	"github.com/gritse/zutto/Tools/release/internal/github"
	"github.com/gritse/zutto/Tools/release/internal/ops"
)

// Effects is the only way the model starts work. Each returns a command whose
// message brings the answer back; tests hand the model a fake that records what
// was asked for.
type Effects interface {
	Load() tea.Cmd                       // -> loadedMsg
	Plan(action board.Action) tea.Cmd    // -> plannedMsg
	Do(token any) tea.Cmd                // -> doneMsg
	Prepare(stable, beta string) tea.Cmd // -> preparedMsg
	Publish(review ops.Review) tea.Cmd   // -> doneMsg
	Discard(token any) tea.Cmd           // -> nothing
	Details(tag string) tea.Cmd          // -> detailsMsg
	Cancel() tea.Cmd                     // stops what runs
}

type loadedMsg struct{ snapshot ops.Snapshot }

type stepMsg struct{ step ops.Step }

type plannedMsg struct {
	plan  ops.Plan
	token any
	err   error
}

type preparedMsg struct {
	review ops.Review
	err    error
}

type doneMsg struct{ report ops.Report }

type detailsMsg struct {
	tag  string
	view github.View
	err  error
}

// lendMsg asks the model for the terminal for a program; done gets its end.
type lendMsg struct {
	cmd  *exec.Cmd
	done chan error
}

// LendMsg is the message that lends the terminal to a program, for main's runner.
func LendMsg(cmd *exec.Cmd, done chan error) tea.Msg {
	return lendMsg{cmd: cmd, done: done}
}

// RealEffects runs the actions of ops, one at a time, and turns their steps into
// messages.
type RealEffects struct {
	Env  ops.Env
	Send func(tea.Msg)

	mu     sync.Mutex
	cancel context.CancelFunc
}

func (e *RealEffects) start() context.Context {
	e.mu.Lock()
	defer e.mu.Unlock()

	ctx, cancel := context.WithCancel(context.Background())
	e.cancel = cancel

	return ctx
}

func (e *RealEffects) env() ops.Env {
	env := e.Env
	env.Step = func(step ops.Step) {
		if e.Send != nil {
			e.Send(stepMsg{step: step})
		}
	}

	return env
}

func (e *RealEffects) Load() tea.Cmd {
	return func() tea.Msg {
		env := e.Env
		env.Step = nil

		return loadedMsg{snapshot: ops.Load(e.start(), env)}
	}
}

func (e *RealEffects) Plan(action board.Action) tea.Cmd {
	return func() tea.Msg {
		ctx, env := e.start(), e.env()

		var plan ops.Plan
		var token any
		var err error

		switch action.Kind {
		case board.NewTag:
			plan, token, err = ops.PlanNewTag(ctx, env)
		case board.PushTag:
			plan, token, err = ops.PlanPushTag(ctx, env, action.Tag)
		case board.RunWorkflow:
			plan, token, err = ops.PlanRunWorkflow(ctx, env, action.Tag)
		case board.Promote:
			plan, token, err = ops.PlanPromote(ctx, env, action.Tag)
		case board.MakeLatest:
			plan, token, err = ops.PlanMakeLatest(ctx, env, action.Tag)
		case board.EditNotes:
			plan, token, err = ops.PlanNotes(ctx, env, action.Tag)
		case board.DeleteTag:
			plan, token, err = ops.PlanDeleteTag(ctx, env, action.Tag)
		}

		return plannedMsg{plan: plan, token: token, err: err}
	}
}

func (e *RealEffects) Do(token any) tea.Cmd {
	return func() tea.Msg {
		ctx, env := e.start(), e.env()

		switch t := token.(type) {
		case ops.NewTag:
			return doneMsg{report: ops.DoNewTag(ctx, env, t)}
		case ops.PushTag:
			return doneMsg{report: ops.DoPushTag(ctx, env, t)}
		case ops.DeleteTag:
			return doneMsg{report: ops.DoDeleteTag(ctx, env, t)}
		case ops.Single:
			return doneMsg{report: ops.DoSingle(ctx, env, t)}
		}

		return doneMsg{report: ops.Report{Failure: "nothing to do"}}
	}
}

func (e *RealEffects) Prepare(stable, beta string) tea.Cmd {
	return func() tea.Msg {
		review, err := ops.Prepare(e.start(), e.env(), stable, beta)

		return preparedMsg{review: review, err: err}
	}
}

func (e *RealEffects) Publish(review ops.Review) tea.Cmd {
	return func() tea.Msg {
		return doneMsg{report: ops.Publish(e.start(), e.env(), review)}
	}
}

func (e *RealEffects) Discard(token any) tea.Cmd {
	return func() tea.Msg {
		switch t := token.(type) {
		case ops.Review:
			ops.Discard(t)
		case ops.Single:
			ops.DiscardSingle(t)
		}

		return nil
	}
}

func (e *RealEffects) Details(tag string) tea.Cmd {
	return func() tea.Msg {
		env := e.Env
		result := env.Runner.Run(e.start(), github.ViewRelease(env.Settings.Repository, tag))

		if !result.OK() {
			return detailsMsg{tag: tag, err: ops.Failure{Text: "the release cannot be read: " + result.FirstLine()}}
		}

		view, err := github.ParseView(result.Out)

		return detailsMsg{tag: tag, view: view, err: err}
	}
}

func (e *RealEffects) Cancel() tea.Cmd {
	return func() tea.Msg {
		e.mu.Lock()
		defer e.mu.Unlock()

		if e.cancel != nil {
			e.cancel()
		}

		return nil
	}
}
