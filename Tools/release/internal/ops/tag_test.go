package ops

import (
	"context"
	"reflect"
	"strings"
	"testing"

	"github.com/gritse/zutto/Tools/release/internal/run"
)

func TestANewTagIsPlannedAsThreeArgumentLists(t *testing.T) {
	w := newWorld(t)
	plan, tag, err := PlanNewTag(w.ctx(), w.env)

	if err != nil {
		t.Fatal(err)
	}

	want := []string{
		"git -C " + w.env.Repository + " tag -s -m 'Zutto 0.1.4' v0.1.4 " + head,
		"git -C " + w.env.Repository + " push --quiet origin refs/tags/v0.1.4:refs/tags/v0.1.4",
		"git -C " + w.env.Repository + " push --quiet github refs/tags/v0.1.4:refs/tags/v0.1.4",
	}

	if !reflect.DeepEqual(strs(plan.Commands), want) || tag.Tag != "v0.1.4" || !plan.Commands[0].Terminal {
		t.Fatal(strs(plan.Commands))
	}

	if len(w.writes()) != 0 {
		t.Fatal("the plan wrote", w.writes())
	}
}

func TestANewTagIsRefusedForEachMainThatDiffers(t *testing.T) {
	for _, c := range []struct {
		name string
		set  func(w *world)
		says string
	}{
		{"origin", func(w *world) { w.origin["refs/heads/main"] = other }, "main is 13369d5 here, 73ac5b9 on origin, 13369d5 on github"},
		{"github", func(w *world) { w.github["refs/heads/main"] = other }, "main is 13369d5 here, 13369d5 on origin, 73ac5b9 on github"},
		{"checkout", func(w *world) { w.f.Prepend("git rev-parse refs/heads/main^{commit}", ok(other+"\n")) }, "main is 73ac5b9 here, 13369d5 on origin, 13369d5 on github"},
		{"missing", func(w *world) { delete(w.github, "refs/heads/main") }, "nowhere on github"},
	} {
		w := newWorld(t)
		c.set(w)
		_, _, err := PlanNewTag(w.ctx(), w.env)

		if err == nil || !strings.Contains(err.Error(), c.says) {
			t.Errorf("%s: %v", c.name, err)
		}
	}
}

func TestANewTagIsRefusedForATagThatIsAnywhere(t *testing.T) {
	for _, where := range []string{"the checkout", "origin", "github"} {
		w := newWorld(t)

		switch where {
		case "the checkout":
			w.local["v0.1.4"] = tagObj
		case "origin":
			w.origin["refs/tags/v0.1.4"] = tagObj
		case "github":
			w.github["refs/tags/v0.1.4"] = tagObj
		}

		_, _, err := PlanNewTag(w.ctx(), w.env)

		if err == nil || !strings.Contains(err.Error(), "v0.1.4 is in "+where+" already") {
			t.Errorf("%s: %v", where, err)
		}
	}
}

func TestANewTagIsRefusedForAVersionThatCannotBeRead(t *testing.T) {
	w := newWorld(t)
	w.version = "$(VERSION)"
	_, _, err := PlanNewTag(w.ctx(), w.env)

	if err == nil || !strings.Contains(err.Error(), "MARKETING_VERSION") {
		t.Fatal(err)
	}
}

func TestANewTagIsRefusedWhenARemoteCannotBeReached(t *testing.T) {
	w := newWorld(t)
	w.f.Fail("git ls-remote origin", "ssh: connect to host: Connection refused")
	_, _, err := PlanNewTag(w.ctx(), w.env)

	if err == nil || !strings.Contains(err.Error(), "origin cannot be reached: ssh: connect") {
		t.Fatal(err)
	}
}

// pushed makes a push land on the world's remote.
func (w *world) pushed() {
	w.f.Answer("git push", func(c run.Command) run.Result {
		refs := w.origin

		if c.Argv[5] == "github" {
			refs = w.github
		}

		tag := strings.TrimPrefix(strings.Split(c.Argv[6], ":")[0], "refs/tags/")
		refs["refs/tags/"+tag] = w.local[tag]

		return ok("")
	})
	w.f.Answer("git tag", func(c run.Command) run.Result {
		w.local[c.Argv[len(c.Argv)-2]] = tagObj

		return ok("")
	})
}

func newTag(t *testing.T, w *world) (Plan, Report) {
	t.Helper()

	plan, tag, err := PlanNewTag(w.ctx(), w.env)

	if err != nil {
		t.Fatal(err)
	}

	return plan, DoNewTag(w.ctx(), w.env, tag)
}

func outcomes(r Report) []Outcome {
	var said []Outcome

	for _, remote := range r.Remotes {
		said = append(said, remote.Outcome)
	}

	return said
}

func TestANewTagIsSignedAndPushedToOriginThenGitHub(t *testing.T) {
	w := newWorld(t)
	w.pushed()
	plan, report := newTag(t, w)

	if !report.Done || report.Stage != Published || !reflect.DeepEqual(outcomes(report), []Outcome{HasIt, HasIt}) {
		t.Fatalf("%+v", report)
	}

	// The plan cannot lie: what wrote is the plan, in its order.
	if !reflect.DeepEqual(w.writes(), strs(plan.Commands)) {
		t.Fatalf("%v\n%v", w.writes(), strs(plan.Commands))
	}
}

func TestATagThatCannotBeSignedIsNotPushed(t *testing.T) {
	w := newWorld(t)
	w.f.Fail("git tag", "error: gpg failed to sign the data")
	_, report := newTag(t, w)

	if report.Done || report.Stage != Before || len(w.f.Called("git push")) != 0 || !strings.Contains(report.Failure, "can git sign?") {
		t.Fatalf("%+v", report)
	}
}

func TestAPushRefusedByOriginLeavesGitHubNotTried(t *testing.T) {
	w := newWorld(t)
	w.pushed()
	w.f.Fail("git push --quiet origin", "remote: Permission denied")
	_, report := newTag(t, w)

	if !reflect.DeepEqual(outcomes(report), []Outcome{DoesNotHaveIt, NotTried}) || len(w.f.Called("git push --quiet github")) != 0 {
		t.Fatalf("%+v", report)
	}

	contains(t, report.Failure, "origin refused the push: remote: Permission denied")
	contains(t, report.Failure, "u pushes it")

	if len(w.f.Called("git tag -d")) != 0 || len(w.f.Called("git push --delete")) != 0 {
		t.Fatal("the tag was deleted")
	}
}

func TestAPushRefusedByGitHubAfterOrigin(t *testing.T) {
	w := newWorld(t)
	w.pushed()
	w.f.Fail("git push --quiet github", "fatal: Authentication failed")
	_, report := newTag(t, w)

	if !reflect.DeepEqual(outcomes(report), []Outcome{HasIt, DoesNotHaveIt}) || report.Stage != Publishing {
		t.Fatalf("%+v", report)
	}
}

func TestAPushThatSaidItFailedButLanded(t *testing.T) {
	w := newWorld(t)
	w.pushed()
	w.f.Prepend("git push --quiet origin", run.Result{Status: 1, Err: "error: RPC failed; curl 56\n"})
	w.f.Prepend("git ls-remote origin refs/tags/v0.1.4", ok(tagObj+"\trefs/tags/v0.1.4\n"))
	_, report := newTag(t, w)

	if !report.Done || !reflect.DeepEqual(outcomes(report), []Outcome{HasIt, HasIt}) {
		t.Fatalf("%+v", report)
	}

	contains(t, report.Remotes[0].Detail, "the push said it failed (error: RPC failed; curl 56), but origin has it")
}

func TestAPushToARemoteThatCannotBeAsked(t *testing.T) {
	w := newWorld(t)
	w.pushed()
	w.f.Fail("git push --quiet origin", "Connection reset")
	w.f.Fail("git ls-remote origin refs/tags/v0.1.4", "Connection refused")
	_, report := newTag(t, w)

	if !reflect.DeepEqual(outcomes(report), []Outcome{NotKnown, NotTried}) {
		t.Fatalf("%+v", report)
	}

	contains(t, report.Failure, "cannot be asked whether it took it")
}

func TestAPushThatLandedAnotherObjectDoesNotHaveIt(t *testing.T) {
	w := newWorld(t)
	w.pushed()
	w.f.Fail("git push --quiet github", "! [rejected] (already exists)")
	w.f.Prepend("git ls-remote github refs/tags/v0.1.4", ok(other+"\trefs/tags/v0.1.4\n"))
	_, report := newTag(t, w)

	if !reflect.DeepEqual(outcomes(report), []Outcome{HasIt, DoesNotHaveIt}) {
		t.Fatalf("%+v", report)
	}

	contains(t, report.Remotes[1].Detail, "github has another v0.1.4 (73ac5b9)")
}

func TestAnInterruptDuringThePushMayHaveGoneThrough(t *testing.T) {
	w := newWorld(t)
	w.pushed()
	ctx, cancel := context.WithCancel(context.Background())
	w.f.CancelAt, w.f.Cancel = "git push --quiet github", cancel
	_, tag, _ := PlanNewTag(ctx, w.env)
	report := DoNewTag(ctx, w.env, tag)

	if !report.Interrupted || report.Stage != Publishing || !reflect.DeepEqual(outcomes(report), []Outcome{HasIt, NotKnown}) {
		t.Fatalf("%+v", report)
	}

	contains(t, report.Failure, "the push may have gone through")
}

func TestAnInterruptBeforeThePushPublishedNothing(t *testing.T) {
	w := newWorld(t)
	ctx, cancel := context.WithCancel(context.Background())
	w.f.CancelAt, w.f.Cancel = "git tag", cancel
	_, tag, _ := PlanNewTag(ctx, w.env)
	report := DoNewTag(ctx, w.env, tag)

	if !report.Interrupted || report.Stage != Before || report.Failure != "Interrupted: nothing was published." || len(w.f.Called("git push")) != 0 {
		t.Fatalf("%+v", report)
	}
}

func TestPushingATagGoesOnlyToTheRemotesThatLackIt(t *testing.T) {
	w := newWorld(t)
	w.local["v0.1.4"] = tagObj
	w.origin["refs/tags/v0.1.4"] = tagObj
	w.pushed()
	plan, p, err := PlanPushTag(w.ctx(), w.env, "v0.1.4")

	if err != nil {
		t.Fatal(err)
	}

	if want := []string{"git -C " + w.env.Repository + " push --quiet github refs/tags/v0.1.4:refs/tags/v0.1.4"}; !reflect.DeepEqual(strs(plan.Commands), want) {
		t.Fatal(strs(plan.Commands))
	}

	report := DoPushTag(w.ctx(), w.env, p)

	if !report.Done || !reflect.DeepEqual(w.writes(), strs(plan.Commands)) {
		t.Fatalf("%+v", report)
	}
}

func TestPushingATagIsRefused(t *testing.T) {
	for _, c := range []struct {
		name string
		set  func(w *world)
		says string
	}{
		{"not in the checkout", func(w *world) {}, "v0.1.4 is not in the checkout: fetch it first"},
		{"another object", func(w *world) { w.local["v0.1.4"] = tagObj; w.github["refs/tags/v0.1.4"] = other }, "github has another v0.1.4 (73ac5b9) than the checkout (1111111)"},
		{"both have it", func(w *world) {
			w.local["v0.1.4"] = tagObj
			w.github["refs/tags/v0.1.4"] = tagObj
			w.origin["refs/tags/v0.1.4"] = tagObj
		}, "both remotes have v0.1.4"},
	} {
		w := newWorld(t)
		c.set(w)
		_, _, err := PlanPushTag(w.ctx(), w.env, "v0.1.4")

		if err == nil || !strings.Contains(err.Error(), c.says) {
			t.Errorf("%s: %v", c.name, err)
		}
	}
}
