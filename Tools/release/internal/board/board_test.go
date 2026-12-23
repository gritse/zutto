package board

import (
	"reflect"
	"strings"
	"testing"

	"github.com/gritse/zutto/Tools/release/internal/fakes/snapshot"
	"github.com/gritse/zutto/Tools/release/internal/github"
	"github.com/gritse/zutto/Tools/release/internal/ops"
	"github.com/gritse/zutto/Tools/release/internal/repo"
)

func rowOf(t *testing.T, s ops.Snapshot, tag string) Row {
	t.Helper()

	for _, r := range Rows(s) {
		if r.Tag == tag {
			return r
		}
	}

	t.Fatalf("no row %s", tag)

	return Row{}
}

func TestTheRowsOfToday(t *testing.T) {
	var got []string

	for _, r := range Rows(snapshot.Today()) {
		got = append(got, strings.Join([]string{r.Tag, r.Commit, r.On, r.Release, r.Run, r.Appcast}, "|"))
	}

	want := []string{
		"v0.1.4|13369d56|· · ·|not tagged yet||",
		"v0.3|3faa629d|L · ·|||",
		"v0.2|2eee0000|L · ·|||",
		"v0.1.3|13369d56|L O G|prerelease|done|",
		"v0.1.2|53b792ba|L O G|release · latest|done|stable",
		"v0.1.1|02fb27e0|L O G|release||",
		"v0.1|0a1b2c3d|L O G|release||",
	}

	if !reflect.DeepEqual(got, want) {
		t.Fatalf("\n%s\n%s", strings.Join(got, "\n"), strings.Join(want, "\n"))
	}
}

func TestATagWhoseObjectDiffersIsMarked(t *testing.T) {
	s := snapshot.Today()
	s.GitHub.Refs.Tags["v0.1.3"] = repo.TagRef{Object: "ffff", Commit: "ffff"}

	if r := rowOf(t, s, "v0.1.3"); r.On != "L O !" || !r.Differs {
		t.Fatal(r.On)
	}
}

func TestATagThatIsNotAVersionComesLastAndTakesNoAction(t *testing.T) {
	s := snapshot.Today()
	s.Local = append(s.Local, repo.LocalTag{Name: "before-rename", Object: "b", Commit: "b"})
	rows := Rows(s)

	if rows[len(rows)-1].Tag != "before-rename" {
		t.Fatal(rows)
	}

	for _, kind := range Kinds[1:] {
		if _, why := Check(s, rows[len(rows)-1], kind); !strings.Contains(why, "not a tag of a version") {
			t.Errorf("%s: %q", kind.Label(), why)
		}
	}
}

func refusal(t *testing.T, s ops.Snapshot, tag string, kind Kind) string {
	t.Helper()

	_, why := Check(s, rowOf(t, s, tag), kind)

	return why
}

func TestWhichActionsEachKindOfRowTakes(t *testing.T) {
	s := snapshot.Today()
	cases := []struct {
		tag  string
		kind Kind
		why  string
	}{
		{"v0.1.4", NewTag, ""},
		{"v0.1.4", PushTag, "v0.1.4 is not tagged yet: n makes it"},
		{"v0.1.3", NewTag, "a new tag is made on the first row, v0.1.4"},
		{"v0.1.3", PushTag, "both remotes have v0.1.3"},
		{"v0.1.3", RunWorkflow, "v0.1.3 has a release already"},
		{"v0.1.3", Promote, ""},
		{"v0.1.3", MakeLatest, "v0.1.3 is a prerelease: promote it (p)"},
		{"v0.1.3", EditNotes, ""},
		{"v0.1.2", Promote, "v0.1.2 is a full release already"},
		{"v0.1.2", MakeLatest, "v0.1.2 is the latest already"},
		{"v0.1.1", MakeLatest, ""},
		{"v0.3", PushTag, ""},
		{"v0.3", RunWorkflow, "v0.3 is not on github: push it first (u)"},
		{"v0.3", Promote, "v0.3 has no release: start the workflow on it (w)"},
		{"v0.3", EditNotes, "v0.3 has no release"},
		{"v0.3", DeleteTag, ""},
		{"v0.1.3", DeleteTag, "v0.1.3 has a release: only a tag without one is deleted"},
		{"v0.1.4", DeleteTag, "v0.1.4 is not tagged yet: n makes it"},
	}

	for _, c := range cases {
		if got := refusal(t, s, c.tag, c.kind); got != c.why {
			t.Errorf("%s %s: %q, want %q", c.kind.Key(), c.tag, got, c.why)
		}
	}
}

func TestATaggedVersionWithoutARunTakesTheWorkflow(t *testing.T) {
	s := snapshot.Tagged()

	if why := refusal(t, s, "v0.1.4", RunWorkflow); why != "" {
		t.Fatal(why)
	}

	if _, ok := Proposal(s); ok {
		t.Fatal("a proposal for a tag that is there")
	}

	if why := refusal(t, s, "v0.1.3", NewTag); why != "v0.1.4 is tagged already: raise MARKETING_VERSION for a new tag" {
		t.Fatal(why)
	}

	s.Runs = append(s.Runs, github.Run{HeadBranch: "v0.1.4", HeadSha: snapshot.Head, Status: "queued"})

	if why := refusal(t, s, "v0.1.4", RunWorkflow); why != "v0.1.4 has a run under way (queued)" {
		t.Fatal(why)
	}
}

func TestATagIsNotDeletedWhileAReleaseMayBeThereOrComing(t *testing.T) {
	s := snapshot.Tagged()

	if why := refusal(t, s, "v0.1.4", DeleteTag); why != "" {
		t.Fatal(why)
	}

	// A run for another commit of the same name publishes the tag's release too.
	s.Runs = append(s.Runs, github.Run{HeadBranch: "v0.1.4", HeadSha: "another", Status: "queued"})

	if why := refusal(t, s, "v0.1.4", DeleteTag); why != "v0.1.4 has a run under way (queued), which would publish its release" {
		t.Fatal(why)
	}

	s = snapshot.Tagged()
	s.Releases, s.ReleasesErr = nil, "gh cannot list the releases: HTTP 502"

	if why := refusal(t, s, "v0.1.4", DeleteTag); why != "whether v0.1.4 has a release is not known: gh cannot list the releases: HTTP 502" {
		t.Fatal(why)
	}
}

func TestANewTagIsRefusedOnTheScreenWhenTheMainsDiffer(t *testing.T) {
	s := snapshot.Today()
	s.Origin.Refs.Heads["main"] = "73ac5b993bc8dbb0021f708094b0f27e84a97b2f"

	if why := refusal(t, s, "v0.1.4", NewTag); why != "main is 13369d5 here, 73ac5b9 on origin, 13369d5 on github: a tag is made only when the three are one commit" {
		t.Fatal(why)
	}
}

func TestEveryActionIsRefusedWhenTheRemotesAreWrong(t *testing.T) {
	s := snapshot.Today()
	s.URLErr = "the github remote is x, not gritse/zutto on github.com: nothing is pushed and gh is not asked"

	for _, kind := range Kinds {
		tag := "v0.1.3"

		if kind == NewTag {
			tag = "v0.1.4"
		}

		if why := refusal(t, s, tag, kind); why != s.URLErr {
			t.Errorf("%s: %q", kind.Label(), why)
		}
	}
}

func TestThePickerSaysWhyAReleaseCannotBeTaken(t *testing.T) {
	s := snapshot.Today()
	stable := Options(s, Pending{}, Stable)
	beta := Options(s, Pending{}, Beta)

	if stable[0].Tag != "" || beta[0].Tag != "" {
		t.Fatal("the first option is not none")
	}

	said := func(options []Option) map[string]string {
		m := map[string]string{}

		for _, o := range options[1:] {
			m[o.Tag] = o.Refusal
		}

		return m
	}

	if got := said(stable); !reflect.DeepEqual(got, map[string]string{"v0.1.3": "a prerelease: promote it in Tags first", "v0.1.2": "", "v0.1.1": "", "v0.1": ""}) {
		t.Fatal(got)
	}

	if got := said(beta); !reflect.DeepEqual(got, map[string]string{"v0.1.3": "", "v0.1.2": "not newer than stable (0.1.2)", "v0.1.1": "not newer than stable (0.1.2)", "v0.1": "not newer than stable (0.1.2)"}) {
		t.Fatal(got)
	}
}

func TestABetaThatStableReachesIsTakenOutAndSaid(t *testing.T) {
	s := snapshot.Today()
	p, said := Choose(s, Pending{}, Beta, "v0.1.3")

	if len(said) != 0 || !reflect.DeepEqual(PendingLines(s, p), []string{"beta none -> v0.1.3"}) {
		t.Fatal(said, PendingLines(s, p))
	}

	p, said = Choose(s, p, Stable, "v0.1.3")

	if !reflect.DeepEqual(said, []string{"beta v0.1.3 is taken out: stable reaches it"}) || p.Beta != (Choice{Set: true, Tag: ""}) {
		t.Fatal(said, p)
	}

	if !reflect.DeepEqual(PendingLines(s, p), []string{"stable v0.1.2 -> v0.1.3"}) {
		t.Fatal(PendingLines(s, p))
	}
}

func TestStableGoingBackIsWarned(t *testing.T) {
	s := snapshot.Today()
	_, said := Choose(s, Pending{}, Stable, "v0.1.1")

	if !reflect.DeepEqual(said, []string{"stable goes back from 0.1.2 to 0.1.1: apps that have 0.1.2 keep it"}) {
		t.Fatal(said)
	}
}

func TestTheFlags(t *testing.T) {
	s := snapshot.Today()

	if flags := Flags(s, Pending{}); !reflect.DeepEqual(flags, []string{"GitHub's latest release is v0.1.2, as the stable slot."}) {
		t.Fatal(flags)
	}

	s.Releases[0].IsLatest, s.Releases[1].IsLatest = true, false
	s.Pages.Relation = repo.OriginBehind
	s.Pages.Feed.Entries[0].URL = "https://example.com/Zutto-0.1.2.zip"
	flags := strings.Join(Flags(s, Pending{}), "\n")

	for _, want := range []string{"GitHub's latest is v0.1.3, the stable slot is v0.1.2.", "origin's gh-pages is behind github's", "0.1.2's archive is https://example.com/Zutto-0.1.2.zip, not this repository's release."} {
		if !strings.Contains(flags, want) {
			t.Errorf("%q not in\n%s", want, flags)
		}
	}

	s.Pages.Relation = repo.Diverged

	if !strings.Contains(strings.Join(Flags(s, Pending{}), "\n"), "diverged") {
		t.Fatal("diverged is not said")
	}
}

func TestTheSlotLines(t *testing.T) {
	s := snapshot.Today()

	if got := strings.Join(SlotCells(s, Stable), "|"); got != "v0.1.2|build 4|release · latest|since 16 Dec 2026" {
		t.Fatal(got)
	}

	if got := strings.Join(SlotCells(s, Beta), "|"); got != "none" {
		t.Fatal(got)
	}
}
