package ops

import (
	"context"
	"strings"

	"github.com/gritse/zutto/Tools/release/internal/github"
	"github.com/gritse/zutto/Tools/release/internal/repo"
	"github.com/gritse/zutto/Tools/release/internal/run"
)

// DeleteTag is a planned deletion of a tag that has no release.
type DeleteTag struct {
	Tag     string
	Remotes []string // those that have it: the plan's first commands, one each
	Local   string   // the checkout's object, or "" when it has none: the last command
	Plan    Plan
}

// PlanDeleteTag plans the deletion of a tag wherever it is. It reads the places and
// the releases anew, and refuses a tag that has a release, a draft too, or may have
// one that is not known, and one with a run under way, which would publish it.
func PlanDeleteTag(ctx context.Context, env Env, tag string) (Plan, DeleteTag, error) {
	origin := readRemote(ctx, env, repo.Origin)
	gitHub := readRemote(ctx, env, repo.GitHub)

	if ctx.Err() != nil {
		return Plan{}, DeleteTag{}, errInterrupted
	}

	for _, remote := range []RemoteState{origin, gitHub} {
		if !remote.Reached {
			return Plan{}, DeleteTag{}, failf("%s", remote.Err)
		}
	}

	if err := requireGitHub(env, origin, gitHub); err != nil {
		return Plan{}, DeleteTag{}, err
	}

	local, err := localTagObject(ctx, env, tag)

	if err != nil {
		return Plan{}, DeleteTag{}, err
	}

	if err := requireNoRelease(ctx, env, tag); err != nil {
		return Plan{}, DeleteTag{}, err
	}

	d := DeleteTag{Tag: tag, Local: local}
	objects := map[string]bool{}
	var commands []run.Command
	var places, named []string

	for _, remote := range []RemoteState{origin, gitHub} {
		if ref, ok := remote.Has(tag); ok {
			d.Remotes = append(d.Remotes, remote.Name)
			commands = append(commands, repo.DeleteRemoteTag(env.Repository, remote.Name, tag))
			places = append(places, remote.Name)
			named = append(named, remote.Name+" "+repo.Short(ref.Object))
			objects[ref.Object] = true
		}
	}

	if local != "" {
		commands = append(commands, repo.DeleteTag(env.Repository, tag))
		places = append(places, "the checkout")
		named = append(named, "the checkout "+repo.Short(local))
		objects[local] = true
	}

	if len(commands) == 0 {
		return Plan{}, DeleteTag{}, failf("%s is nowhere: there is nothing to delete", tag)
	}

	notes := []string{tag + " has no release, and no run of " + env.Settings.Workflow + " is under way on it."}

	if len(objects) > 1 {
		notes = append(notes, "Warning: the places do not have the same object: "+strings.Join(named, ", ")+". All of them are deleted.")
	}

	if len(d.Remotes) == 0 {
		notes = append(notes, "Only the checkout has it: no remote has a copy.")
	}

	d.Plan = Plan{Title: "Delete " + tag + " from " + strings.Join(places, ", "), Commands: commands, Notes: notes}

	return d.Plan, d, nil
}

// requireNoRelease refuses a tag that has a release, or may have or get one.
func requireNoRelease(ctx context.Context, env Env, tag string) error {
	releases, err := readReleases(ctx, env)

	if err != nil {
		return err
	}

	if release, ok := find(releases, tag); ok {
		return failf("%s has a release (%s): only a tag without one is deleted", tag, release.Kind())
	}

	if len(releases) >= github.ListLimit {
		return failf("gh listed the %d newest releases alone: whether %s has an older one is not known", github.ListLimit, tag)
	}

	result, err := env.must(ctx, github.ListRuns(env.Settings.Repository, env.Settings.Workflow), "gh cannot list the runs")

	if err != nil {
		return err
	}

	runs, err := github.ParseRuns(result.Out)

	if err != nil {
		return err
	}

	if r, ok := github.UnderWayOn(runs, tag); ok {
		return failf("%s has a run under way (%s), which would publish its release: %s", tag, r.State(env.now()), r.URL)
	}

	return nil
}

// DoDeleteTag deletes the tag on the remotes, then in the checkout, which keeps it
// when a remote does not: deleting it again (d) finishes the job.
func DoDeleteTag(ctx context.Context, env Env, d DeleteTag) Report {
	const remedy = "deleting the tag again (d) finishes it"

	report := Report{Title: d.Plan.Title}
	pushes := make([]push, len(d.Remotes))

	for index, remote := range d.Remotes {
		pushes[index] = push{remote: remote, command: d.Plan.Commands[index], wanted: Gone, check: func(ctx context.Context) (Outcome, string) {
			return checkGone(ctx, env, remote, d.Tag)
		}}
	}

	var err error
	report.Remotes, err = pushAll(ctx, env, pushes)

	if err != nil {
		report.fail(err, Publishing, remedy)

		if !report.Interrupted {
			report.Failure = strings.TrimRight(report.Failure, ".") + ". What was not deleted stays: " + remedy + "."
		}

		return report
	}

	if d.Local != "" {
		step := env.begin("Delete from the checkout")
		_, err := env.must(ctx, d.Plan.Commands[len(d.Remotes)], "the checkout's %s could not be deleted", d.Tag)

		if err != nil {
			report.fail(step.fail(err), Publishing, remedy)

			if report.Interrupted {
				report.Failure = "Interrupted: the checkout may still have " + d.Tag + ". Refresh (r) to see; " + remedy + "."
			}

			return report
		}

		step.done("")
		report.say("The checkout's %s was object %s: until git cleans it up, git update-ref refs/tags/%s %s brings it back.", d.Tag, repo.Short(d.Local), d.Tag, d.Local)
	}

	report.Stage, report.Done = Published, true
	report.say("%s is deleted.", d.Tag)

	return report
}

// checkGone asks a remote whether a tag is gone from it.
func checkGone(ctx context.Context, env Env, remote, tag string) (Outcome, string) {
	result, err := env.run(ctx, repo.LsRemote(env.Repository, remote, "refs/tags/"+tag))

	if err != nil || !result.OK() {
		return NotKnown, result.FirstLine()
	}

	if _, ok := repo.ParseLsRemote(result.Out).Tags[tag]; ok {
		return StillHasIt, ""
	}

	return Gone, ""
}
