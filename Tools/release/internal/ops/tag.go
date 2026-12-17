package ops

import (
	"context"
	"strings"

	"github.com/gritse/zutto/Tools/release/internal/repo"
	"github.com/gritse/zutto/Tools/release/internal/run"
	"github.com/gritse/zutto/Tools/release/internal/version"
)

// NewTag is a planned tag of the version at the branch's head.
type NewTag struct {
	Version string
	Tag     string
	Commit  string
	Plan    Plan
}

// PlanNewTag reads the branch on the checkout and both remotes and the version
// anew, never the screen's copy, and plans the signed tag and its two pushes.
func PlanNewTag(ctx context.Context, env Env) (Plan, NewTag, error) {
	branch := env.Settings.Branch
	head, err := readHead(ctx, env)

	if err != nil {
		return Plan{}, NewTag{}, err
	}

	origin := readRemote(ctx, env, repo.Origin)
	gitHub := readRemote(ctx, env, repo.GitHub)

	if ctx.Err() != nil {
		return Plan{}, NewTag{}, errInterrupted
	}

	for _, remote := range []RemoteState{origin, gitHub} {
		if !remote.Reached {
			return Plan{}, NewTag{}, failf("%s", remote.Err)
		}
	}

	if err := requireGitHub(env, origin, gitHub); err != nil {
		return Plan{}, NewTag{}, err
	}

	if origin.Refs.Heads[branch] != head || gitHub.Refs.Heads[branch] != head {
		return Plan{}, NewTag{}, failf("%s: a tag is made only when the three are one commit", mains(branch, head, origin, gitHub))
	}

	v, err := readVersion(ctx, env, head)

	if err != nil {
		return Plan{}, NewTag{}, err
	}

	tag := version.Tag(v)
	local, err := localTagObject(ctx, env, tag)

	if err != nil {
		return Plan{}, NewTag{}, err
	}

	var where []string

	if local != "" {
		where = append(where, "the checkout")
	}

	for _, remote := range []RemoteState{origin, gitHub} {
		if _, ok := remote.Has(tag); ok {
			where = append(where, remote.Name)
		}
	}

	if len(where) > 0 {
		return Plan{}, NewTag{}, failf("%s is in %s already: raise MARKETING_VERSION for a new tag", tag, strings.Join(where, ", "))
	}

	plan := Plan{
		Title: "Tag " + tag + " on " + repo.Short8(head) + " and push it to origin and github",
		Commands: []run.Command{
			repo.MakeTag(env.Repository, tag, v, head),
			repo.PushTag(env.Repository, repo.Origin, tag),
			repo.PushTag(env.Repository, repo.GitHub, tag),
		},
		Notes: []string{
			"The tag is signed: git may ask for the signing key's passphrase.",
			"Pushed to origin first; github is not tried when origin does not take it.",
		},
	}

	return plan, NewTag{Version: v, Tag: tag, Commit: head, Plan: plan}, nil
}

// DoNewTag makes the tag and pushes it. The tag stays in the checkout whatever the
// pushes do; pushing it again (u) finishes the job.
func DoNewTag(ctx context.Context, env Env, t NewTag) Report {
	report := Report{Title: t.Plan.Title}
	step := env.begin("Sign the tag %s", t.Tag)
	result, err := env.run(ctx, t.Plan.Commands[0])

	if err == nil && !result.OK() {
		err = failf("the tag could not be made (can git sign?)")
	}

	if err != nil {
		report.fail(step.fail(err), Before, "")

		return report
	}

	step.done("")
	report.say("%s is in the checkout, signed.", t.Tag)

	pushes := tagPushes(env, t.Tag, t.Plan.Commands[1:])
	report.Remotes, err = pushAll(ctx, env, pushes)

	if err != nil {
		report.fail(err, Publishing, "pushing the tag again (u) finishes it")

		if !report.Interrupted {
			report.Failure = strings.TrimRight(report.Failure, ".") + ". The tag stays in the checkout: u pushes it to the remotes that lack it."
		}

		return report
	}

	report.Stage, report.Done = Published, true
	report.say("Both remotes have %s. Next: start the workflow on it (w).", t.Tag)

	return report
}

// tagPushes pairs each push of a tag with its check.
func tagPushes(env Env, tag string, commands []run.Command) []push {
	pushes := make([]push, len(commands))

	for index, command := range commands {
		remote := command.Argv[5] // git -C <repo> push --quiet <remote> …

		pushes[index] = push{remote: remote, command: command, check: func(ctx context.Context) (Outcome, string) {
			return checkTag(ctx, env, remote, tag)
		}}
	}

	return pushes
}

// checkTag asks a remote whether it has the checkout's tag object.
func checkTag(ctx context.Context, env Env, remote, tag string) (Outcome, string) {
	local, err := localTagObject(ctx, env, tag)

	if err != nil || local == "" {
		return NotKnown, "the checkout's tag cannot be read"
	}

	result, err := env.run(ctx, repo.LsRemote(env.Repository, remote, "refs/tags/"+tag))

	if err != nil || !result.OK() {
		return NotKnown, result.FirstLine()
	}

	refs := repo.ParseLsRemote(result.Out)

	if ref, ok := refs.Tags[tag]; ok && ref.Object == local {
		return HasIt, ""
	} else if ok {
		return DoesNotHaveIt, remote + " has another " + tag + " (" + repo.Short(ref.Object) + ")"
	}

	return DoesNotHaveIt, ""
}

// localTagObject is the object of the checkout's tag, or "" when it has none.
func localTagObject(ctx context.Context, env Env, tag string) (string, error) {
	result, err := env.run(ctx, repo.TagObject(env.Repository, tag))

	if err != nil {
		return "", err
	}

	if result.Status == 1 && strings.TrimSpace(result.Out) == "" {
		return "", nil
	}

	if !result.OK() {
		return "", failf("the checkout's tag %s cannot be read: %s", tag, result.FirstLine())
	}

	return strings.TrimSpace(result.Out), nil
}

// PushTag is a planned push of a tag to the remotes that lack it.
type PushTag struct {
	Tag  string
	Plan Plan
}

// PlanPushTag plans the push of a checkout's tag to the remotes that lack it. A
// remote that has another object under the name refuses it, and so does a tag that
// is not in the checkout.
func PlanPushTag(ctx context.Context, env Env, tag string) (Plan, PushTag, error) {
	local, err := localTagObject(ctx, env, tag)

	if err != nil {
		return Plan{}, PushTag{}, err
	}

	origin := readRemote(ctx, env, repo.Origin)
	gitHub := readRemote(ctx, env, repo.GitHub)

	if ctx.Err() != nil {
		return Plan{}, PushTag{}, errInterrupted
	}

	if local == "" {
		return Plan{}, PushTag{}, failf("%s is not in the checkout: fetch it first (git fetch <remote> tag %s)", tag, tag)
	}

	for _, remote := range []RemoteState{origin, gitHub} {
		if !remote.Reached {
			return Plan{}, PushTag{}, failf("%s", remote.Err)
		}
	}

	if err := requireGitHub(env, origin, gitHub); err != nil {
		return Plan{}, PushTag{}, err
	}

	var commands []run.Command
	var names []string

	for _, remote := range []RemoteState{origin, gitHub} {
		ref, ok := remote.Has(tag)

		switch {
		case ok && ref.Object != local:
			return Plan{}, PushTag{}, failf("%s has another %s (%s) than the checkout (%s): the tool never moves a tag", remote.Name, tag, repo.Short(ref.Object), repo.Short(local))
		case !ok:
			commands = append(commands, repo.PushTag(env.Repository, remote.Name, tag))
			names = append(names, remote.Name)
		}
	}

	if len(commands) == 0 {
		return Plan{}, PushTag{}, failf("both remotes have %s", tag)
	}

	plan := Plan{Title: "Push " + tag + " to " + strings.Join(names, " and "), Commands: commands}

	return plan, PushTag{Tag: tag, Plan: plan}, nil
}

// DoPushTag pushes the tag.
func DoPushTag(ctx context.Context, env Env, p PushTag) Report {
	report := Report{Title: p.Plan.Title}
	outcomes, err := pushAll(ctx, env, tagPushes(env, p.Tag, p.Plan.Commands))
	report.Remotes = outcomes

	if err != nil {
		report.fail(err, Publishing, "pushing the tag again (u) finishes it")

		return report
	}

	report.Stage, report.Done = Published, true
	report.say("Both remotes have %s.", p.Tag)

	return report
}
