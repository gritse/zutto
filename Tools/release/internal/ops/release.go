package ops

import (
	"context"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/gritse/zutto/Tools/release/internal/github"
	"github.com/gritse/zutto/Tools/release/internal/repo"
	"github.com/gritse/zutto/Tools/release/internal/run"
	"github.com/gritse/zutto/Tools/release/internal/version"
)

// Single is a planned action of one command on GitHub: the workflow, promote,
// make latest, the notes.
type Single struct {
	Tag  string
	Plan Plan
	Work string // the notes' folder, removed after
	Next string // what the report says after it
}

// readReleases lists the releases anew.
func readReleases(ctx context.Context, env Env) ([]github.Release, error) {
	result, err := env.must(ctx, github.ListReleases(env.Settings.Repository), "gh cannot list the releases")

	if err != nil {
		return nil, err
	}

	return github.ParseReleases(result.Out)
}

func find(releases []github.Release, tag string) (github.Release, bool) {
	for _, release := range releases {
		if release.TagName == tag {
			return release, true
		}
	}

	return github.Release{}, false
}

func latestOf(releases []github.Release) (github.Release, bool) {
	for _, release := range releases {
		if release.IsLatest {
			return release, true
		}
	}

	return github.Release{}, false
}

// requireGitHubOnly reads both remotes' addresses for an action that asks gh.
func requireGitHubOnly(ctx context.Context, env Env) error {
	origin := RemoteState{Name: repo.Origin}
	gitHub := RemoteState{Name: repo.GitHub}

	for _, remote := range []*RemoteState{&origin, &gitHub} {
		for _, push := range []bool{false, true} {
			result, err := env.run(ctx, repo.URL(env.Repository, remote.Name, push))

			if err != nil {
				return err
			}

			if result.OK() {
				url := repo.Resolve(env.Repository, strings.TrimSpace(result.Out))

				if push {
					remote.PushURL = url
				} else {
					remote.URL = url
				}
			}
		}
	}

	return requireGitHub(env, origin, gitHub)
}

// PlanRunWorkflow plans the start of the release workflow on a tag: on github, the
// checkout's object when the checkout has it, with no release, and no run under way
// for its commit. A failed or cancelled run does not refuse it.
func PlanRunWorkflow(ctx context.Context, env Env, tag string) (Plan, Single, error) {
	if err := requireGitHubOnly(ctx, env); err != nil {
		return Plan{}, Single{}, err
	}

	gitHub := readRemote(ctx, env, repo.GitHub)

	if ctx.Err() != nil {
		return Plan{}, Single{}, errInterrupted
	}

	if !gitHub.Reached {
		return Plan{}, Single{}, failf("%s", gitHub.Err)
	}

	ref, ok := gitHub.Has(tag)

	if !ok {
		return Plan{}, Single{}, failf("%s is not on github: push it first (u)", tag)
	}

	local, err := localTagObject(ctx, env, tag)

	if err != nil {
		return Plan{}, Single{}, err
	}

	if local != "" && local != ref.Object {
		return Plan{}, Single{}, failf("github's %s (%s) is not the checkout's (%s)", tag, repo.Short(ref.Object), repo.Short(local))
	}

	releases, err := readReleases(ctx, env)

	if err != nil {
		return Plan{}, Single{}, err
	}

	if release, ok := find(releases, tag); ok {
		return Plan{}, Single{}, failf("%s has a release already (%s)", tag, release.Kind())
	}

	result, err := env.must(ctx, github.ListRuns(env.Settings.Repository, env.Settings.Workflow), "gh cannot list the runs")

	if err != nil {
		return Plan{}, Single{}, err
	}

	runs, err := github.ParseRuns(result.Out)

	if err != nil {
		return Plan{}, Single{}, err
	}

	var notes []string

	if r, ok := github.RunOf(runs, tag, ref.Commit); ok {
		if r.UnderWay() {
			return Plan{}, Single{}, failf("%s has a run under way (%s): %s", tag, r.State(env.now()), r.URL)
		}

		notes = append(notes, fmt.Sprintf("Its last run %s: %s", r.State(env.now()), r.URL))
	}

	plan := Plan{
		Title:    "Start " + env.Settings.Workflow + " on " + tag + " (" + repo.Short8(ref.Commit) + ")",
		Commands: []run.Command{github.RunWorkflow(env.Settings.Repository, env.Settings.Workflow, tag)},
		Notes:    append(notes, "It publishes a prerelease when it is done; nothing is offered to installed apps until the appcast has it."),
	}

	return plan, Single{Tag: tag, Plan: plan, Next: "The run takes a moment to appear: refresh (r)."}, nil
}

// PlanPromote plans making a prerelease a full release and GitHub's latest.
func PlanPromote(ctx context.Context, env Env, tag string) (Plan, Single, error) {
	if err := requireGitHubOnly(ctx, env); err != nil {
		return Plan{}, Single{}, err
	}

	releases, err := readReleases(ctx, env)

	if err != nil {
		return Plan{}, Single{}, err
	}

	release, ok := find(releases, tag)

	switch {
	case !ok:
		return Plan{}, Single{}, failf("%s has no release: start the workflow on it (w)", tag)
	case release.IsDraft:
		return Plan{}, Single{}, failf("%s is a draft: publish it on GitHub first", tag)
	case !release.IsPrerelease:
		return Plan{}, Single{}, failf("%s is a full release already", tag)
	}

	latest, hasLatest := latestOf(releases)
	note := tag + " becomes a full release and GitHub's latest"

	if hasLatest {
		note += ", which is " + latest.TagName + " now"
	} else {
		note += "; there is no latest now"
	}

	notes := []string{note + "."}

	if hasLatest && older(tag, latest.TagName) {
		notes = append(notes, "Warning: "+tag+" is older than "+latest.TagName+": GitHub's latest would go back.")
	}

	notes = append(notes, "Installed apps are offered it only when the appcast's stable slot has it.")
	plan := Plan{
		Title:    "Promote " + tag + " to a full release, the latest",
		Commands: []run.Command{github.Promote(env.Settings.Repository, tag)},
		Notes:    notes,
	}

	return plan, Single{Tag: tag, Plan: plan, Next: "Next: put it into the stable slot (tab 2)."}, nil
}

// PlanMakeLatest plans making a full release GitHub's latest.
func PlanMakeLatest(ctx context.Context, env Env, tag string) (Plan, Single, error) {
	if err := requireGitHubOnly(ctx, env); err != nil {
		return Plan{}, Single{}, err
	}

	releases, err := readReleases(ctx, env)

	if err != nil {
		return Plan{}, Single{}, err
	}

	release, ok := find(releases, tag)

	switch {
	case !ok:
		return Plan{}, Single{}, failf("%s has no release", tag)
	case release.IsDraft:
		return Plan{}, Single{}, failf("%s is a draft: publish it on GitHub first", tag)
	case release.IsPrerelease:
		return Plan{}, Single{}, failf("%s is a prerelease: promote it (p)", tag)
	case release.IsLatest:
		return Plan{}, Single{}, failf("%s is the latest already", tag)
	}

	notes := []string{"GitHub's latest becomes " + tag + "."}

	if latest, ok := latestOf(releases); ok {
		notes[0] = "GitHub's latest becomes " + tag + "; it is " + latest.TagName + " now."

		if older(tag, latest.TagName) {
			notes = append(notes, "Warning: "+tag+" is older than "+latest.TagName+": GitHub's latest would go back.")
		}
	}

	plan := Plan{
		Title:    "Make " + tag + " GitHub's latest release",
		Commands: []run.Command{github.MakeLatest(env.Settings.Repository, tag)},
		Notes:    notes,
	}

	return plan, Single{Tag: tag, Plan: plan}, nil
}

func older(tag, than string) bool {
	a, okA := version.OfTag(tag)
	b, okB := version.OfTag(than)

	return okA && okB && version.Compare(a, b) < 0
}

// PlanNotes reads the release's body, hands its notes (the part above "Built
// from") to the editor, and plans the edit of the release with what comes back.
// Notes that did not change, or that are not UTF-8, are said and nothing is planned.
func PlanNotes(ctx context.Context, env Env, tag string) (Plan, Single, error) {
	if err := requireGitHubOnly(ctx, env); err != nil {
		return Plan{}, Single{}, err
	}

	result, err := env.must(ctx, github.Body(env.Settings.Repository, tag), "the release %s cannot be read", tag)

	if err != nil {
		return Plan{}, Single{}, err
	}

	view, err := github.ParseView(result.Out)

	if err != nil {
		return Plan{}, Single{}, err
	}

	work, err := env.workFolder()

	if err != nil {
		return Plan{}, Single{}, err
	}

	keep := false

	defer func() {
		if !keep {
			os.RemoveAll(work)
		}
	}()

	before := github.NotesOf(view.Body)
	path := filepath.Join(work, "notes.md")

	if err := os.WriteFile(path, []byte(notesFileText(before)), 0o600); err != nil {
		return Plan{}, Single{}, failf("the notes cannot be written to %s: %v", path, err)
	}

	editor := Editor(env.getenv)
	command := run.Command{Argv: append(editor, path), Terminal: true, Timeout: 24 * time.Hour}
	edited, err := env.run(ctx, command)

	if err != nil {
		return Plan{}, Single{}, err
	}

	if !edited.OK() {
		return Plan{}, Single{}, failf("the editor (%s) ended with status %d: the notes are not changed", strings.Join(editor, " "), edited.Status)
	}

	data, err := os.ReadFile(path)

	if err != nil {
		return Plan{}, Single{}, failf("the notes cannot be read back: %v", err)
	}

	if !utf8.Valid(data) {
		return Plan{}, Single{}, failf("the notes are not UTF-8 text: nothing is changed")
	}

	after := strings.TrimSpace(strings.ReplaceAll(string(data), "\r\n", "\n"))

	if after == before {
		return Plan{}, Single{}, failf("the notes of %s did not change: nothing is done", tag)
	}

	merged := github.MergeNotes(after, view.Body)
	mergedPath := filepath.Join(work, "release-notes.md")

	if err := os.WriteFile(mergedPath, []byte(merged), 0o600); err != nil {
		return Plan{}, Single{}, failf("the notes cannot be written to %s: %v", mergedPath, err)
	}

	plan := Plan{
		Title:    "Give " + tag + " these notes",
		Commands: []run.Command{github.EditNotes(env.Settings.Repository, tag, mergedPath)},
		Notes:    []string{"The release's body becomes the text below. The appcast takes the notes at the next Apply of a slot that has " + tag + "."},
		Preview:  merged,
	}

	keep = true

	return plan, Single{Tag: tag, Plan: plan, Work: work, Next: "Apply the slot that has it (tab 2) to put the notes into the appcast."}, nil
}

func notesFileText(notes string) string {
	if notes == "" {
		return ""
	}

	return notes + "\n"
}

// Editor is the editor's argument list: $VISUAL, else $EDITOR, else vi, split at
// spaces, never given to a shell.
func Editor(getenv func(string) string) []string {
	for _, name := range []string{"VISUAL", "EDITOR"} {
		if fields := strings.Fields(getenv(name)); len(fields) > 0 {
			return fields
		}
	}

	return []string{"vi"}
}

// DoSingle runs a single action's command.
func DoSingle(ctx context.Context, env Env, s Single) Report {
	report := Report{Title: s.Plan.Title}

	if s.Work != "" {
		defer os.RemoveAll(s.Work)
	}

	for _, command := range s.Plan.Commands {
		step := env.begin("%s", s.Plan.Title)

		if _, err := env.must(ctx, command, "%s failed", command.Name()); err != nil {
			report.fail(step.fail(err), Before, "")

			return report
		}

		step.done("")
	}

	report.Stage, report.Done = Published, true
	report.say("Done: %s.", lowerFirst(s.Plan.Title))

	if s.Next != "" {
		report.say("%s", s.Next)
	}

	return report
}

// DiscardSingle removes what a planned action left.
func DiscardSingle(s Single) {
	if s.Work != "" {
		os.RemoveAll(s.Work)
	}
}

func lowerFirst(text string) string {
	if text == "" {
		return text
	}

	return strings.ToLower(text[:1]) + text[1:]
}
