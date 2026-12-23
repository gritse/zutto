package ops

import (
	"context"
	"reflect"
	"strings"
	"testing"

	"github.com/gritse/zutto/Tools/release/internal/run"
)

// deletes makes a deletion land on the world's remote or checkout.
func (w *world) deletes() {
	w.f.Answer("git push --delete", func(c run.Command) run.Result {
		refs := w.origin

		if c.Argv[6] == "github" {
			refs = w.github
		}

		delete(refs, c.Argv[7])

		return ok("")
	})
	w.f.Answer("git tag -d", func(c run.Command) run.Result {
		delete(w.local, c.Argv[len(c.Argv)-1])

		return ok("")
	})
}

// everywhere puts v0.1.4, which has no release, into the checkout and both remotes.
func (w *world) everywhere() {
	w.local["v0.1.4"] = tagObj
	w.origin["refs/tags/v0.1.4"] = tagObj
	w.github["refs/tags/v0.1.4"] = tagObj
	w.deletes()
}

func deleteTag(t *testing.T, ctx context.Context, w *world) (Plan, Report) {
	t.Helper()

	plan, d, err := PlanDeleteTag(ctx, w.env, "v0.1.4")

	if err != nil {
		t.Fatal(err)
	}

	return plan, DoDeleteTag(ctx, w.env, d)
}

func TestATagWithoutAReleaseIsDeletedOnTheRemotesThenInTheCheckout(t *testing.T) {
	w := newWorld(t)
	w.everywhere()
	plan, report := deleteTag(t, w.ctx(), w)

	if !report.Done || report.Stage != Published || !reflect.DeepEqual(outcomes(report), []Outcome{Gone, Gone}) {
		t.Fatalf("%+v", report)
	}

	want := []string{
		"git -C " + w.env.Repository + " push --quiet --delete origin refs/tags/v0.1.4",
		"git -C " + w.env.Repository + " push --quiet --delete github refs/tags/v0.1.4",
		"git -C " + w.env.Repository + " tag -d v0.1.4",
	}

	if !reflect.DeepEqual(strs(plan.Commands), want) || !reflect.DeepEqual(w.writes(), want) {
		t.Fatalf("%v\n%v", strs(plan.Commands), w.writes())
	}

	if plan.Title != "Delete v0.1.4 from origin, github, the checkout" {
		t.Fatal(plan.Title)
	}

	contains(t, report.Text(), "git update-ref refs/tags/v0.1.4 "+tagObj)
}

func TestATagIsDeletedOnlyWhereItIs(t *testing.T) {
	for _, c := range []struct {
		name string
		set  func(w *world)
		runs []string
		note string
	}{
		{"the checkout alone", func(w *world) { w.local["v0.1.4"] = tagObj }, []string{"tag -d v0.1.4"}, "Only the checkout has it"},
		{"github alone", func(w *world) { w.github["refs/tags/v0.1.4"] = tagObj }, []string{"push --quiet --delete github refs/tags/v0.1.4"}, "has no release"},
		{"two objects", func(w *world) { w.local["v0.1.4"] = tagObj; w.github["refs/tags/v0.1.4"] = other }, []string{"push --quiet --delete github refs/tags/v0.1.4", "tag -d v0.1.4"}, "do not have the same object: github 73ac5b9, the checkout 1111111"},
	} {
		w := newWorld(t)
		c.set(w)
		w.deletes()
		plan, report := deleteTag(t, w.ctx(), w)

		var want []string

		for _, command := range c.runs {
			want = append(want, "git -C "+w.env.Repository+" "+command)
		}

		if !report.Done || !reflect.DeepEqual(w.writes(), want) {
			t.Errorf("%s: %v\n%+v", c.name, w.writes(), report)
		}

		contains(t, strings.Join(plan.Notes, " "), c.note)
	}
}

func TestDeletingATagIsRefused(t *testing.T) {
	run4 := func(status string) string {
		return `[{"databaseId":1,"headBranch":"v0.1.4","headSha":"` + other + `","status":"` + status + `","conclusion":"","createdAt":"2026-12-18T09:55:00Z","url":"https://run","event":"workflow_dispatch"}]`
	}

	var many []string

	for range 100 {
		many = append(many, `{"tagName":"v9"}`)
	}

	for _, c := range []struct {
		name string
		tag  string
		set  func(w *world)
		says string
	}{
		{"a release", "v0.1.3", func(w *world) {}, "v0.1.3 has a release (prerelease): only a tag without one is deleted"},
		{"a draft", "v0.1.4", func(w *world) { w.releases = `[{"tagName":"v0.1.4","isDraft":true}]` }, "v0.1.4 has a release (draft)"},
		{"the releases cannot be read", "v0.1.4", func(w *world) { w.f.Fail("gh release list", "HTTP 502") }, "gh cannot list the releases: HTTP 502"},
		{"more releases than are listed", "v0.1.4", func(w *world) { w.releases = "[" + strings.Join(many, ",") + "]" }, "whether v0.1.4 has an older one is not known"},
		{"a run under way for another commit", "v0.1.4", func(w *world) { w.runs = run4("in_progress") }, "v0.1.4 has a run under way (building 5m), which would publish its release: https://run"},
		{"the runs cannot be read", "v0.1.4", func(w *world) { w.f.Fail("gh run list", "HTTP 502") }, "gh cannot list the runs: HTTP 502"},
		{"a remote cannot be reached", "v0.1.4", func(w *world) { w.f.Fail("git ls-remote origin", "refused") }, "origin cannot be reached: refused"},
		{"nowhere", "v0.1.9", func(w *world) {}, "v0.1.9 is nowhere"},
	} {
		w := newWorld(t)
		w.everywhere()
		c.set(w)
		_, _, err := PlanDeleteTag(w.ctx(), w.env, c.tag)

		if err == nil || !strings.Contains(err.Error(), c.says) {
			t.Errorf("%s: %v", c.name, err)
		}

		if len(w.writes()) != 0 {
			t.Errorf("%s: %v", c.name, w.writes())
		}
	}

	// A run that ended refuses nothing.
	w := newWorld(t)
	w.everywhere()
	w.runs = run4("completed")

	if _, _, err := PlanDeleteTag(w.ctx(), w.env, "v0.1.4"); err != nil {
		t.Error(err)
	}
}

func TestADeletionOriginRefusesLeavesTheRest(t *testing.T) {
	w := newWorld(t)
	w.everywhere()
	w.f.Fail("git push --delete origin", "remote: Permission denied")
	_, report := deleteTag(t, w.ctx(), w)

	if report.Done || !reflect.DeepEqual(outcomes(report), []Outcome{StillHasIt, NotTried}) {
		t.Fatalf("%+v", report)
	}

	if len(w.f.Called("git push --delete github")) != 0 || len(w.f.Called("git tag -d")) != 0 {
		t.Fatal(w.writes())
	}

	contains(t, report.Failure, "origin refused the push: remote: Permission denied. What was not deleted stays: deleting the tag again (d) finishes it.")
}

// refusesGitHub fails the deletions on github.
type refusesGitHub struct{ run.Runner }

func (r refusesGitHub) Run(ctx context.Context, c run.Command) run.Result {
	if strings.Contains(c.String(), "--delete github") {
		return run.Result{Status: 1, Err: "fatal: Authentication failed\n"}
	}

	return r.Runner.Run(ctx, c)
}

func TestADeletionGitHubRefusesIsFinishedByTheNextOne(t *testing.T) {
	w := newWorld(t)
	w.everywhere()
	plan, d, err := PlanDeleteTag(w.ctx(), w.env, "v0.1.4")

	if err != nil || len(plan.Commands) != 3 {
		t.Fatal(err, strs(plan.Commands))
	}

	refusing := w.env
	refusing.Runner = refusesGitHub{w.f}
	report := DoDeleteTag(w.ctx(), refusing, d)

	if !reflect.DeepEqual(outcomes(report), []Outcome{Gone, StillHasIt}) || w.local["v0.1.4"] == "" {
		t.Fatalf("%+v", report)
	}

	plan, report = deleteTag(t, w.ctx(), w)

	if !report.Done || len(plan.Commands) != 2 || w.local["v0.1.4"] != "" || w.github["refs/tags/v0.1.4"] != "" {
		t.Fatalf("%+v\n%v", report, strs(plan.Commands))
	}
}

func TestADeletionThatSaidItFailedButLanded(t *testing.T) {
	w := newWorld(t)
	w.everywhere()
	w.f.Fail("git push --delete origin", "error: RPC failed")
	w.f.Prepend("git ls-remote origin refs/tags/v0.1.4", ok(""))
	_, report := deleteTag(t, w.ctx(), w)

	if !report.Done || !reflect.DeepEqual(outcomes(report), []Outcome{Gone, Gone}) {
		t.Fatalf("%+v", report)
	}

	contains(t, report.Remotes[0].Detail, "the push said it failed (error: RPC failed), but origin does not have it any more")
}

func TestAnInterruptBeforeTheCheckoutsTagIsDeleted(t *testing.T) {
	w := newWorld(t)
	w.everywhere()
	ctx, cancel := context.WithCancel(context.Background())
	w.f.CancelAt, w.f.Cancel = "git tag -d", cancel
	_, report := deleteTag(t, ctx, w)

	if !report.Interrupted || report.Done || !reflect.DeepEqual(outcomes(report), []Outcome{Gone, Gone}) {
		t.Fatalf("%+v", report)
	}

	contains(t, report.Failure, "the checkout may still have v0.1.4")
}
