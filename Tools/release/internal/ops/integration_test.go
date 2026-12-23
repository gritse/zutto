//go:build integration

package ops_test

// The actions with real git: two bare repositories, signed tags and commits, the
// cache, pushes that a remote refuses. gh is played; on Linux the Mac's tools and
// Sparkle's are played too. With ZUTTO_RELEASE_MAC=1 (on a Mac), the Mac's tools are
// the real ones, Sparkle's are SPARKLE_BIN's, the archives are the real releases'
// in ZUTTO_RELEASE_ZIPS, and the key is the file ZUTTO_RELEASE_KEY.

import (
	"context"
	"encoding/json"
	"os"
	"path/filepath"
	"runtime"
	"strings"
	"testing"
	"time"

	"github.com/gritse/zutto/Tools/release/internal/appcast"
	"github.com/gritse/zutto/Tools/release/internal/board"
	"github.com/gritse/zutto/Tools/release/internal/fakes/playground"
	"github.com/gritse/zutto/Tools/release/internal/ops"
	"github.com/gritse/zutto/Tools/release/internal/repo"
	"github.com/gritse/zutto/Tools/release/internal/run"
	"github.com/gritse/zutto/Tools/release/internal/settings"
)

// The public key of Zutto's real updates, which the real archives carry.
const realPublicKey = "gLjFOnbpXSBvWBCJyEMBaHaLVVJHddVLcDv3N9Qi8uA="

var played string

func mac() bool { return os.Getenv("ZUTTO_RELEASE_MAC") == "1" }

func TestMain(m *testing.M) {
	folder, err := os.MkdirTemp("", "played-")

	if err != nil {
		panic(err)
	}

	played = filepath.Join(folder, "played")
	goTool := filepath.Join(runtime.GOROOT(), "bin", "go")
	result := run.Exec{}.Run(context.Background(), run.Command{Argv: []string{goTool, "build", "-o", played, "../fakes/cmd/played"}})

	if !result.OK() {
		panic("the played programs cannot be built: " + result.Err)
	}

	code := m.Run()
	os.RemoveAll(folder)
	os.Exit(code)
}

type world struct {
	t   *testing.T
	p   *playground.Playground
	env ops.Env
}

func newWorld(t *testing.T, version string) *world {
	t.Helper()

	dir := t.TempDir()
	options := playground.Options{Played: played, Version: version}

	if mac() {
		options.Mac = true
		options.SparkleBin = os.Getenv("SPARKLE_BIN")
		options.Zips = os.Getenv("ZUTTO_RELEASE_ZIPS")
		options.KeyFile = os.Getenv("ZUTTO_RELEASE_KEY")
		options.AppFeed = settings.ZuttoFeed
		options.AppPublicKey = realPublicKey

		if options.SparkleBin == "" || options.Zips == "" || options.KeyFile == "" {
			t.Fatal("ZUTTO_RELEASE_MAC=1 needs SPARKLE_BIN, ZUTTO_RELEASE_ZIPS and ZUTTO_RELEASE_KEY")
		}
	}

	p, err := playground.New(dir, options)

	if err != nil {
		t.Fatal(err)
	}

	for _, variable := range p.Env {
		name, value, _ := strings.Cut(variable, "=")
		t.Setenv(name, value)
	}

	s, err := p.Settings()

	if err != nil {
		t.Fatal(err)
	}

	temp := filepath.Join(dir, "tmp")
	os.MkdirAll(temp, 0o755)

	return &world{t: t, p: p, env: ops.Env{
		Runner: run.Exec{}, Settings: s, Repository: p.Work, Cache: p.Cache, Home: dir,
		SparkleBin: p.SparkleBin, Now: time.Now, Temp: temp,
	}}
}

func (w *world) ctx() context.Context { return context.Background() }

func (w *world) git(dir string, arguments ...string) string {
	w.t.Helper()

	out, err := w.p.Run(dir, append([]string{"git"}, arguments...)...)

	if err != nil {
		w.t.Fatal(err)
	}

	return strings.TrimSpace(out)
}

func (w *world) tag() ops.Report {
	w.t.Helper()

	_, tag, err := ops.PlanNewTag(w.ctx(), w.env)

	if err != nil {
		w.t.Fatal(err)
	}

	return ops.DoNewTag(w.ctx(), w.env, tag)
}

func (w *world) single(plan func(context.Context, ops.Env, string) (ops.Plan, ops.Single, error), tag string) ops.Report {
	w.t.Helper()

	_, single, err := plan(w.ctx(), w.env, tag)

	if err != nil {
		w.t.Fatal(err)
	}

	report := ops.DoSingle(w.ctx(), w.env, single)

	if !report.Done {
		w.t.Fatalf("%+v", report)
	}

	return report
}

func (w *world) prepare(stable, beta string) ops.Review {
	w.t.Helper()

	review, err := ops.Prepare(w.ctx(), w.env, stable, beta)

	if err != nil {
		w.t.Fatal(err)
	}

	return review
}

func (w *world) apply(stable, beta string) ops.Report {
	w.t.Helper()

	return ops.Publish(w.ctx(), w.env, w.prepare(stable, beta))
}

func (w *world) pages(bare string) string {
	return w.git(bare, "rev-parse", "gh-pages")
}

func (w *world) feed(bare string) appcast.Feed {
	w.t.Helper()

	feed, err := appcast.Parse([]byte(w.git(bare, "show", "gh-pages:appcast.xml")))

	if err != nil {
		w.t.Fatal(err)
	}

	return feed
}

func (w *world) ghLog() string {
	data, _ := os.ReadFile(w.p.State + ".log")

	return string(data)
}

type release struct {
	TagName      string `json:"tagName"`
	IsPrerelease bool   `json:"isPrerelease"`
	IsLatest     bool   `json:"isLatest"`
	Body         string `json:"body"`
}

func (w *world) releases() map[string]release {
	data, _ := os.ReadFile(w.p.State)
	var state struct{ Releases []release }
	json.Unmarshal(data, &state)
	found := map[string]release{}

	for _, r := range state.Releases {
		found[r.TagName] = r
	}

	return found
}

func outcomes(r ops.Report) string {
	var said []string

	for _, remote := range r.Remotes {
		said = append(said, remote.Remote+" "+remote.Outcome.String())
	}

	return strings.Join(said, ", ")
}

func TestOneReleaseWalksThrough(t *testing.T) {
	w := newWorld(t, "0.1.2")

	if _, ok := board.Proposal(ops.Load(w.ctx(), w.env)); !ok {
		t.Fatal("no proposal")
	}

	// The tag: a signed tag object on both bare repositories.
	if report := w.tag(); !report.Done {
		t.Fatalf("%+v", report)
	}

	for _, bare := range []string{w.p.Origin, w.p.GitHub} {
		if kind := w.git(bare, "cat-file", "-t", "v0.1.2"); kind != "tag" {
			t.Fatal(kind)
		}

		w.git(bare, "verify-tag", "v0.1.2")
	}

	// The workflow, and its prerelease.
	w.single(ops.PlanRunWorkflow, "v0.1.2")

	if !strings.Contains(w.ghLog(), `"workflow","run","release.yml","-R","example/zutto-trial","--ref","v0.1.2"`) || !w.releases()["v0.1.2"].IsPrerelease {
		t.Fatal(w.ghLog())
	}

	if _, _, err := ops.PlanRunWorkflow(w.ctx(), w.env, "v0.1.2"); err == nil || !strings.Contains(err.Error(), "has a release already") {
		t.Fatal(err)
	}

	// Stable refuses the prerelease; beta takes it, and the first Apply starts gh-pages.
	if _, err := ops.Prepare(w.ctx(), w.env, "v0.1.2", ""); err == nil || !strings.Contains(err.Error(), "prerelease") {
		t.Fatal(err)
	}

	if report := w.apply("", "v0.1.2"); !report.Done {
		t.Fatalf("%+v", report)
	}

	for _, bare := range []string{w.p.Origin, w.p.GitHub} {
		w.git(bare, "verify-commit", "gh-pages")

		if files := w.git(bare, "ls-tree", "--name-only", "gh-pages"); files != ".nojekyll\nappcast.xml" {
			t.Fatal(files)
		}

		if feed := w.feed(bare); len(feed.Entries) != 1 || !feed.Entries[0].Beta || feed.Entries[0].Version != "0.1.2" {
			t.Fatalf("%+v", feed)
		}
	}

	w.verifyPublished()

	// Promote, then stable: beta is taken out.
	w.single(ops.PlanPromote, "v0.1.2")

	if r := w.releases()["v0.1.2"]; r.IsPrerelease || !r.IsLatest {
		t.Fatalf("%+v", r)
	}

	review := w.prepare("v0.1.2", "")

	if review.Message != "Roll out Zutto 0.1.2" {
		t.Fatal(review.Message)
	}

	if report := ops.Publish(w.ctx(), w.env, review); !report.Done {
		t.Fatalf("%+v", report)
	}

	if feed := w.feed(w.p.GitHub); len(feed.Entries) != 1 || feed.Entries[0].Beta {
		t.Fatalf("%+v", feed)
	}

	if again := w.prepare("v0.1.2", ""); again.Case != ops.Nothing {
		t.Fatalf("the same slots again: %+v\n%s", again.Case, again.Diff)
	}

	// The next version, in beta beside it; applied twice, nothing changes.
	if err := w.p.SetVersion("0.1.3"); err != nil {
		t.Fatal(err)
	}

	if report := w.tag(); !report.Done {
		t.Fatalf("%+v", report)
	}

	w.single(ops.PlanRunWorkflow, "v0.1.3")

	if report := w.apply("v0.1.2", "v0.1.3"); !report.Done {
		t.Fatalf("%+v", report)
	}

	if feed := w.feed(w.p.GitHub); len(feed.Entries) != 2 {
		t.Fatalf("%+v", feed)
	}

	w.verifyPublished()

	if again := w.prepare("v0.1.2", "v0.1.3"); again.Case != ops.Nothing {
		t.Fatalf("the same slots again: %+v\n%s", again.Case, again.Diff)
	}

	s := ops.Load(w.ctx(), w.env)

	if s.Pages.Relation != repo.Same || len(s.Pages.Feed.Entries) != 2 {
		t.Fatalf("%+v", s.Pages)
	}
}

// verifyPublished checks the published feed's signature with Sparkle's tool.
func (w *world) verifyPublished() {
	w.t.Helper()

	file := filepath.Join(w.t.TempDir(), "appcast.xml")
	os.WriteFile(file, []byte(w.git(w.p.GitHub, "show", "gh-pages:appcast.xml")+"\n"), 0o644)

	if _, err := w.p.Run(w.p.Dir, filepath.Join(w.p.SparkleBin, "sign_update"), "--ed-key-file", w.p.KeyFile, "--verify", file); err != nil {
		w.t.Fatal(err)
	}
}

func readOnly(t *testing.T, bare string) {
	t.Helper()

	run.Exec{}.Run(context.Background(), run.Command{Argv: []string{"chmod", "-R", "a-w", bare}})
	t.Cleanup(func() { writable(bare) })
}

func writable(bare string) {
	run.Exec{}.Run(context.Background(), run.Command{Argv: []string{"chmod", "-R", "u+w", bare}})
}

func TestARemoteThatRefusesATagAndTheRemedy(t *testing.T) {
	w := newWorld(t, "0.1.2")
	readOnly(t, w.p.Origin)

	report := w.tag()

	if outcomes(report) != "origin does not have it, github not tried" || report.Done {
		t.Fatalf("%+v", report)
	}

	w.git(w.p.Work, "rev-parse", "refs/tags/v0.1.2")

	if out, _ := w.p.Run(w.p.GitHub, "git", "rev-parse", "--verify", "--quiet", "refs/tags/v0.1.2"); out != "" {
		t.Fatal("github has a tag origin refused")
	}

	writable(w.p.Origin)
	_, push, err := ops.PlanPushTag(w.ctx(), w.env, "v0.1.2")

	if err != nil {
		t.Fatal(err)
	}

	if report := ops.DoPushTag(w.ctx(), w.env, push); !report.Done {
		t.Fatalf("%+v", report)
	}

	local := w.git(w.p.Work, "rev-parse", "refs/tags/v0.1.2")

	for _, bare := range []string{w.p.Origin, w.p.GitHub} {
		if got := w.git(bare, "rev-parse", "refs/tags/v0.1.2"); got != local {
			t.Fatal(got, local)
		}
	}

	// github refuses the next one: origin has it, github does not; u finishes.
	if err := w.p.SetVersion("0.1.3"); err != nil {
		t.Fatal(err)
	}

	readOnly(t, w.p.GitHub)

	if report := w.tag(); outcomes(report) != "origin has it, github does not have it" {
		t.Fatalf("%+v", report)
	}

	s := ops.Load(w.ctx(), w.env)

	for _, row := range board.Rows(s) {
		if row.Tag == "v0.1.3" && row.On != "L O ·" {
			t.Fatal(row.On)
		}
	}

	writable(w.p.GitHub)
	_, push, err = ops.PlanPushTag(w.ctx(), w.env, "v0.1.3")

	if err != nil || len(push.Plan.Commands) != 1 {
		t.Fatal(err, push.Plan.Commands)
	}

	if report := ops.DoPushTag(w.ctx(), w.env, push); !report.Done {
		t.Fatalf("%+v", report)
	}
}

func TestATagWithoutAReleaseIsDeletedAndMadeAgain(t *testing.T) {
	w := newWorld(t, "0.1.2")
	w.tag()

	remove := func() ops.Report {
		_, d, err := ops.PlanDeleteTag(w.ctx(), w.env, "v0.1.2")

		if err != nil {
			t.Fatal(err)
		}

		return ops.DoDeleteTag(w.ctx(), w.env, d)
	}

	// github refuses: origin's is gone, the checkout keeps its own; d finishes.
	readOnly(t, w.p.GitHub)

	if report := remove(); outcomes(report) != "origin does not have it any more, github still has it" || report.Done {
		t.Fatalf("%+v", report)
	}

	w.git(w.p.Work, "rev-parse", "refs/tags/v0.1.2")
	writable(w.p.GitHub)

	if report := remove(); !report.Done || outcomes(report) != "github does not have it any more" {
		t.Fatalf("%+v", report)
	}

	for _, place := range []string{w.p.Work, w.p.Origin, w.p.GitHub} {
		if tags := w.git(place, "tag"); strings.Contains(tags, "v0.1.2") {
			t.Fatal(place, tags)
		}
	}

	if _, ok := board.Proposal(ops.Load(w.ctx(), w.env)); !ok {
		t.Fatal("the version is not offered as a new tag again")
	}

	if report := w.tag(); !report.Done {
		t.Fatalf("%+v", report)
	}

	w.single(ops.PlanRunWorkflow, "v0.1.2")

	if _, _, err := ops.PlanDeleteTag(w.ctx(), w.env, "v0.1.2"); err == nil || !strings.Contains(err.Error(), "v0.1.2 has a release (prerelease)") {
		t.Fatal(err)
	}
}

func TestARemoteThatRefusesGhPagesAndTheRemedy(t *testing.T) {
	w := newWorld(t, "0.1.2")
	w.tag()
	w.single(ops.PlanRunWorkflow, "v0.1.2")

	// origin refuses: nothing is published, the cache is as before.
	readOnly(t, w.p.Origin)
	review := w.prepare("", "v0.1.2")
	report := ops.Publish(w.ctx(), w.env, review)

	if outcomes(report) != "origin does not have it, github not tried" || report.Stage != ops.Before || !strings.Contains(report.Failure, "nothing was published") {
		t.Fatalf("%+v", report)
	}

	if out, _ := w.p.Run(w.p.Cache, "git", "rev-parse", "--verify", "--quiet", "HEAD"); out != "" {
		t.Fatal("the cache keeps a commit no remote has")
	}

	writable(w.p.Origin)

	// github refuses: not published yet; Apply again brings it up.
	readOnly(t, w.p.GitHub)
	report = w.apply("", "v0.1.2")

	if outcomes(report) != "origin has it, github does not have it" || !strings.Contains(report.Failure, "Not published yet") {
		t.Fatalf("%+v", report)
	}

	writable(w.p.GitHub)

	if s := ops.Load(w.ctx(), w.env); s.Pages.Relation != repo.OnlyOrigin {
		t.Fatal(s.Pages.Relation)
	}

	again := w.prepare("", "v0.1.2")

	if again.Case != ops.Bring || len(again.Plan.Commands) != 1 {
		t.Fatalf("%+v", again.Plan)
	}

	if report := ops.Publish(w.ctx(), w.env, again); !report.Done {
		t.Fatalf("%+v", report)
	}

	if w.pages(w.p.Origin) != w.pages(w.p.GitHub) {
		t.Fatal("the two differ")
	}
}

func TestGhPagesBehindThenDiverged(t *testing.T) {
	w := newWorld(t, "0.1.2")
	w.tag()
	w.single(ops.PlanRunWorkflow, "v0.1.2")
	w.apply("", "v0.1.2")

	// A commit on github's gh-pages behind the tool's back.
	other := filepath.Join(w.p.Dir, "other")
	w.git(w.p.Dir, "clone", "--quiet", "--branch", "gh-pages", w.p.GitHub, other)
	os.WriteFile(filepath.Join(other, "index.html"), []byte("hello\n"), 0o644)
	w.git(other, "add", "index.html")
	w.git(other, "commit", "--quiet", "-m", "A page by hand")
	w.git(other, "push", "--quiet", "origin", "gh-pages")

	if s := ops.Load(w.ctx(), w.env); s.Pages.Relation != repo.OriginBehind {
		t.Fatal(s.Pages.Relation)
	}

	review := w.prepare("", "v0.1.2")

	if review.Case != ops.Bring || review.Base != w.pages(w.p.GitHub) {
		t.Fatalf("%+v", review)
	}

	if report := ops.Publish(w.ctx(), w.env, review); !report.Done || w.pages(w.p.Origin) != w.pages(w.p.GitHub) {
		t.Fatalf("%+v", report)
	}

	// Then one on each: diverged, refused with both commits named.
	w.git(other, "commit", "--quiet", "--allow-empty", "-m", "On github")
	w.git(other, "push", "--quiet", "origin", "gh-pages")
	w.git(other, "reset", "--quiet", "--hard", "HEAD~1")
	w.git(other, "commit", "--quiet", "--allow-empty", "-m", "On origin")
	w.git(other, "push", "--quiet", "--force", w.p.Origin, "gh-pages")

	_, err := ops.Prepare(w.ctx(), w.env, "", "v0.1.2")

	if err == nil || !strings.Contains(err.Error(), "diverged") || !strings.Contains(err.Error(), repo.Short(w.pages(w.p.Origin))) || !strings.Contains(err.Error(), repo.Short(w.pages(w.p.GitHub))) {
		t.Fatal(err)
	}
}

func TestTheCacheWithAStrayCommitAndAStrayFileIsSetBack(t *testing.T) {
	w := newWorld(t, "0.1.2")
	w.tag()
	w.single(ops.PlanRunWorkflow, "v0.1.2")
	w.apply("", "v0.1.2")
	published := w.pages(w.p.GitHub)

	os.WriteFile(filepath.Join(w.p.Cache, "appcast.xml"), []byte("broken"), 0o644)
	w.git(w.p.Cache, "commit", "--quiet", "-am", "A stray commit")
	os.WriteFile(filepath.Join(w.p.Cache, "stray.txt"), []byte("stray"), 0o644)

	review := w.prepare("", "v0.1.2")

	if review.Case != ops.Nothing || w.git(w.p.Cache, "rev-parse", "HEAD") != published {
		t.Fatalf("%+v", review.Case)
	}

	if _, err := os.Stat(filepath.Join(w.p.Cache, "stray.txt")); !os.IsNotExist(err) {
		t.Fatal("the stray file stays")
	}
}

func TestATagThatDiffersBetweenTheRemotes(t *testing.T) {
	w := newWorld(t, "0.1.2")
	w.git(w.p.Work, "tag", "-m", "another", "v0.1.2")
	w.git(w.p.Work, "push", "--quiet", "github", "v0.1.2")
	w.git(w.p.Work, "tag", "-d", "v0.1.2")
	w.git(w.p.Work, "tag", "-m", "this one", "v0.1.2")
	w.git(w.p.Work, "push", "--quiet", "origin", "v0.1.2")

	s := ops.Load(w.ctx(), w.env)

	for _, row := range board.Rows(s) {
		if row.Tag == "v0.1.2" && (row.On != "L O !" || !row.Differs) {
			t.Fatal(row.On)
		}
	}

	if _, _, err := ops.PlanPushTag(w.ctx(), w.env, "v0.1.2"); err == nil || !strings.Contains(err.Error(), "github has another v0.1.2") {
		t.Fatal(err)
	}

	if _, _, err := ops.PlanRunWorkflow(w.ctx(), w.env, "v0.1.2"); err == nil || !strings.Contains(err.Error(), "is not the checkout's") {
		t.Fatal(err)
	}
}

func TestMainAheadOnOneRemoteRefusesANewTag(t *testing.T) {
	w := newWorld(t, "0.1.2")
	w.git(w.p.Work, "commit", "--quiet", "--allow-empty", "-m", "Only origin has it")
	w.git(w.p.Work, "push", "--quiet", "origin", "main")
	head := w.git(w.p.Work, "rev-parse", "HEAD")

	_, _, err := ops.PlanNewTag(w.ctx(), w.env)

	if err == nil || !strings.Contains(err.Error(), "main is "+repo.Short(head)+" here, "+repo.Short(head)+" on origin, ") {
		t.Fatal(err)
	}

	w.git(w.p.Work, "push", "--quiet", "github", "main")

	if _, _, err := ops.PlanNewTag(w.ctx(), w.env); err != nil {
		t.Fatal(err)
	}
}

func TestNotesGoIntoTheReleaseAndTheFeed(t *testing.T) {
	w := newWorld(t, "0.1.2")
	w.tag()
	w.single(ops.PlanRunWorkflow, "v0.1.2")

	editor := filepath.Join(w.p.Dir, "editor")
	os.WriteFile(editor, []byte("#!/bin/sh\nprintf 'Two lines\\nof **notes** & more.\\n' > \"$1\"\n"), 0o755)
	w.env.Getenv = func(name string) string { return map[string]string{"EDITOR": editor}[name] }

	w.single(ops.PlanNotes, "v0.1.2")

	body := w.releases()["v0.1.2"].Body

	if !strings.HasPrefix(body, "Two lines\nof **notes** & more.\n\nBuilt from ") {
		t.Fatalf("%q", body)
	}

	w.apply("", "v0.1.2")

	if feed := w.feed(w.p.GitHub); feed.Entries[0].Notes != "Two lines\nof **notes** & more." {
		t.Fatalf("%q", feed.Entries[0].Notes)
	}
}

func TestADryRunChangesNothing(t *testing.T) {
	w := newWorld(t, "0.1.2")
	w.tag()
	w.single(ops.PlanRunWorkflow, "v0.1.2")
	w.apply("", "v0.1.2")

	if err := w.p.SetVersion("0.1.3"); err != nil {
		t.Fatal(err)
	}

	before := []string{w.pages(w.p.Origin), w.pages(w.p.GitHub), w.git(w.p.Origin, "tag"), w.git(w.p.GitHub, "tag")}
	state, _ := os.ReadFile(w.p.State)

	dry := w.env
	dry.Runner, dry.DryRun = run.ReadOnly{Inner: run.Exec{}}, true

	if _, tag, err := ops.PlanNewTag(w.ctx(), dry); err != nil {
		t.Fatal(err)
	} else if report := ops.DoNewTag(w.ctx(), dry, tag); report.Done {
		t.Fatal("ReadOnly let a tag through")
	}

	review, err := ops.Prepare(w.ctx(), dry, "", "v0.1.2")

	if err != nil {
		t.Fatal(err)
	}

	ops.Publish(w.ctx(), dry, review)
	ops.PlanPromote(w.ctx(), dry, "v0.1.2")

	after := []string{w.pages(w.p.Origin), w.pages(w.p.GitHub), w.git(w.p.Origin, "tag"), w.git(w.p.GitHub, "tag")}
	stateAfter, _ := os.ReadFile(w.p.State)

	if strings.Join(before, "|") != strings.Join(after, "|") || string(state) != string(stateAfter) {
		t.Fatalf("%v\n%v", before, after)
	}

	if out, _ := w.p.Run(w.p.Work, "git", "rev-parse", "--verify", "--quiet", "refs/tags/v0.1.3"); out != "" {
		t.Fatal("a dry run made a tag")
	}
}
