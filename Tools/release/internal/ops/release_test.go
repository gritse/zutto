package ops

import (
	"os"
	"reflect"
	"strings"
	"testing"

	"github.com/gritse/zutto/Tools/release/internal/run"
)

func (w *world) newTagOnGitHub() {
	w.local["v0.1.4"] = tagObj
	w.github["refs/tags/v0.1.4"] = tagObj
	w.github["refs/tags/v0.1.4^{}"] = head
}

func TestTheWorkflowIsStartedOnATagWithoutARelease(t *testing.T) {
	w := newWorld(t)
	w.newTagOnGitHub()
	w.runs = `[{"databaseId":1,"headBranch":"v0.1.4","headSha":"` + head + `","status":"completed","conclusion":"failure","createdAt":"2026-12-17T10:00:00Z","url":"https://github.com/gritse/zutto/actions/runs/1"}]`
	plan, single, err := PlanRunWorkflow(w.ctx(), w.env, "v0.1.4")

	if err != nil {
		t.Fatal(err)
	}

	if want := []string{"gh workflow run release.yml -R gritse/zutto --ref v0.1.4"}; !reflect.DeepEqual(strs(plan.Commands), want) {
		t.Fatal(strs(plan.Commands))
	}

	contains(t, strings.Join(plan.Notes, "\n"), "Its last run failed")

	report := DoSingle(w.ctx(), w.env, single)

	if !report.Done || !reflect.DeepEqual(w.writes(), strs(plan.Commands)) {
		t.Fatalf("%+v", report)
	}

	contains(t, report.Text(), "refresh (r)")
}

func TestTheWorkflowIsNotStarted(t *testing.T) {
	for _, c := range []struct {
		name, tag string
		set       func(w *world)
		says      string
	}{
		{"a release", "v0.1.3", func(w *world) {}, "v0.1.3 has a release already (prerelease)"},
		{"not on github", "v0.1.4", func(w *world) { w.local["v0.1.4"] = tagObj }, "v0.1.4 is not on github: push it first (u)"},
		{"another object", "v0.1.4", func(w *world) { w.newTagOnGitHub(); w.local["v0.1.4"] = other }, "github's v0.1.4 (1111111) is not the checkout's (73ac5b9)"},
		{"a run under way", "v0.1.4", func(w *world) {
			w.newTagOnGitHub()
			w.runs = `[{"databaseId":2,"headBranch":"v0.1.4","headSha":"` + head + `","status":"in_progress","createdAt":"2026-12-18T09:56:00Z","url":"u2"}]`
		}, "v0.1.4 has a run under way (building 4m)"},
	} {
		w := newWorld(t)
		c.set(w)
		_, _, err := PlanRunWorkflow(w.ctx(), w.env, c.tag)

		if err == nil || !strings.Contains(err.Error(), c.says) {
			t.Errorf("%s: %v", c.name, err)
		}
	}
}

func TestARunOfAnotherCommitDoesNotRefuse(t *testing.T) {
	w := newWorld(t)
	w.newTagOnGitHub()
	w.runs = `[{"databaseId":2,"headBranch":"v0.1.4","headSha":"` + other + `","status":"in_progress","createdAt":"2026-12-18T09:56:00Z","url":"u2"}]`

	if _, _, err := PlanRunWorkflow(w.ctx(), w.env, "v0.1.4"); err != nil {
		t.Fatal(err)
	}
}

func TestPromoteNamesTodaysLatest(t *testing.T) {
	w := newWorld(t)
	plan, single, err := PlanPromote(w.ctx(), w.env, "v0.1.3")

	if err != nil {
		t.Fatal(err)
	}

	if want := []string{"gh release edit v0.1.3 -R gritse/zutto --prerelease=false --latest"}; !reflect.DeepEqual(strs(plan.Commands), want) {
		t.Fatal(strs(plan.Commands))
	}

	contains(t, plan.Notes[0], "v0.1.3 becomes a full release and GitHub's latest, which is v0.1.2 now")

	if strings.Contains(strings.Join(plan.Notes, " "), "Warning") {
		t.Fatal(plan.Notes)
	}

	if report := DoSingle(w.ctx(), w.env, single); !report.Done || !reflect.DeepEqual(w.writes(), strs(plan.Commands)) {
		t.Fatalf("%+v", report)
	}
}

func TestPromotingAnOlderReleaseWarns(t *testing.T) {
	w := newWorld(t)
	w.releases = `[{"tagName":"v0.1.3","isPrerelease":false,"isLatest":true},{"tagName":"v0.1.2","isPrerelease":true}]`
	plan, _, err := PlanPromote(w.ctx(), w.env, "v0.1.2")

	if err != nil {
		t.Fatal(err)
	}

	contains(t, strings.Join(plan.Notes, "\n"), "Warning: v0.1.2 is older than v0.1.3: GitHub's latest would go back.")
}

func TestPromoteAndLatestAreRefused(t *testing.T) {
	w := newWorld(t)
	w.releases = `[{"tagName":"v0.1.4","isDraft":true,"isPrerelease":true},{"tagName":"v0.1.3","isPrerelease":true},{"tagName":"v0.1.2","isLatest":true},{"tagName":"v0.1.1"}]`

	for _, c := range []struct {
		plan func(string) error
		tag  string
		says string
	}{
		{func(tag string) error { _, _, err := PlanPromote(w.ctx(), w.env, tag); return err }, "v0.1.4", "v0.1.4 is a draft"},
		{func(tag string) error { _, _, err := PlanPromote(w.ctx(), w.env, tag); return err }, "v0.1.2", "v0.1.2 is a full release already"},
		{func(tag string) error { _, _, err := PlanPromote(w.ctx(), w.env, tag); return err }, "v0.1.9", "v0.1.9 has no release"},
		{func(tag string) error { _, _, err := PlanMakeLatest(w.ctx(), w.env, tag); return err }, "v0.1.3", "v0.1.3 is a prerelease: promote it (p)"},
		{func(tag string) error { _, _, err := PlanMakeLatest(w.ctx(), w.env, tag); return err }, "v0.1.2", "v0.1.2 is the latest already"},
		{func(tag string) error { _, _, err := PlanMakeLatest(w.ctx(), w.env, tag); return err }, "v0.1.4", "v0.1.4 is a draft"},
	} {
		if err := c.plan(c.tag); err == nil || !strings.Contains(err.Error(), c.says) {
			t.Errorf("%s: %v", c.tag, err)
		}
	}
}

func TestMakeLatest(t *testing.T) {
	w := newWorld(t)
	w.releases = `[{"tagName":"v0.1.3","isLatest":true},{"tagName":"v0.1.2"}]`
	plan, _, err := PlanMakeLatest(w.ctx(), w.env, "v0.1.2")

	if err != nil {
		t.Fatal(err)
	}

	if want := []string{"gh release edit v0.1.2 -R gritse/zutto --latest"}; !reflect.DeepEqual(strs(plan.Commands), want) {
		t.Fatal(strs(plan.Commands))
	}

	contains(t, strings.Join(plan.Notes, "\n"), "it is v0.1.3 now")
	contains(t, strings.Join(plan.Notes, "\n"), "Warning: v0.1.2 is older than v0.1.3")
}

// editor answers the editor's command by writing text into the file it was given.
func (w *world) editor(text []byte) {
	w.f.Answer("code", func(c run.Command) run.Result {
		if !c.Terminal || c.Writes {
			w.t.Errorf("the editor: %+v", c)
		}

		os.WriteFile(c.Argv[len(c.Argv)-1], text, 0o600)

		return ok("")
	})
}

func TestNotesAreEditedAboveTheBuildsText(t *testing.T) {
	w := newWorld(t)
	w.env.Getenv = func(name string) string {
		if name == "EDITOR" {
			return "code --wait"
		}

		return ""
	}
	w.editor([]byte("Two lines\nof **notes**.\n"))
	plan, single, err := PlanNotes(w.ctx(), w.env, "v0.1.3")

	if err != nil {
		t.Fatal(err)
	}

	editor := w.f.Called("code")[0]

	if editor.Argv[1] != "--wait" || !strings.HasSuffix(editor.Argv[2], "/notes.md") {
		t.Fatal(editor.Argv)
	}

	if plan.Preview != "Two lines\nof **notes**.\n\nBuilt from "+head+" by [this run](u).\n" {
		t.Fatalf("%q", plan.Preview)
	}

	file := arg(plan.Commands[0], "--notes-file")
	data, _ := os.ReadFile(file)

	if string(data) != plan.Preview || strs(plan.Commands)[0] != "gh release edit v0.1.3 -R gritse/zutto --notes-file "+file {
		t.Fatal(strs(plan.Commands), string(data))
	}

	if len(w.writes()) != 0 {
		t.Fatal(w.writes())
	}

	DoSingle(w.ctx(), w.env, single)

	if _, err := os.Stat(single.Work); !os.IsNotExist(err) {
		t.Fatal("the work folder stays")
	}
}

func TestTheEditorSeesTheNotesAlone(t *testing.T) {
	w := newWorld(t)
	w.env.Getenv = func(name string) string { return map[string]string{"VISUAL": "code"}[name] }
	var seen string
	w.f.Answer("code", func(c run.Command) run.Result {
		data, _ := os.ReadFile(c.Argv[1])
		seen = string(data)

		return ok("")
	})

	_, _, err := PlanNotes(w.ctx(), w.env, "v0.1.2")

	if seen != "Fixes.\n" || err == nil || !strings.Contains(err.Error(), "did not change: nothing is done") {
		t.Fatalf("%q %v", seen, err)
	}

	if len(w.f.Called("gh release edit")) != 0 {
		t.Fatal("unchanged notes were edited")
	}
}

func TestNotesThatAreNotUTF8AreRefused(t *testing.T) {
	w := newWorld(t)
	w.env.Getenv = func(name string) string { return map[string]string{"EDITOR": "code"}[name] }
	w.editor([]byte("caf\xe9\n"))

	if _, _, err := PlanNotes(w.ctx(), w.env, "v0.1.3"); err == nil || !strings.Contains(err.Error(), "not UTF-8") {
		t.Fatal(err)
	}
}

func TestTheEditorIsVisualThenEditorThenVi(t *testing.T) {
	cases := []struct {
		env  map[string]string
		want []string
	}{
		{map[string]string{"VISUAL": "code -w", "EDITOR": "nano"}, []string{"code", "-w"}},
		{map[string]string{"EDITOR": "nano"}, []string{"nano"}},
		{map[string]string{"VISUAL": "  "}, []string{"vi"}},
	}

	for _, c := range cases {
		if got := Editor(func(name string) string { return c.env[name] }); !reflect.DeepEqual(got, c.want) {
			t.Errorf("%v: %v", c.env, got)
		}
	}
}
