package github

import (
	"os"
	"path/filepath"
	"reflect"
	"strings"
	"testing"
	"time"
)

func read(t *testing.T, name string) string {
	t.Helper()

	data, err := os.ReadFile(filepath.Join("testdata", name))

	if err != nil {
		t.Fatal(err)
	}

	return string(data)
}

func TestTheArgumentLists(t *testing.T) {
	cases := map[string][]string{
		strings.Join(ListReleases("gritse/zutto").Argv, " "):                                       {"gh release list -R gritse/zutto --limit 100 --json tagName,name,isDraft,isPrerelease,isLatest,publishedAt"},
		strings.Join(ListRuns("gritse/zutto", "release.yml").Argv, " "):                            {"gh run list -R gritse/zutto --workflow release.yml --limit 50 --json databaseId,headBranch,headSha,status,conclusion,createdAt,url,event"},
		strings.Join(ViewRelease("gritse/zutto", "v0.1.3").Argv, " "):                              {"gh release view v0.1.3 -R gritse/zutto --json tagName,isDraft,isPrerelease,body,assets"},
		strings.Join(Body("gritse/zutto", "v0.1.3").Argv, " "):                                     {"gh release view v0.1.3 -R gritse/zutto --json body"},
		strings.Join(Download("gritse/zutto", "v0.1.3", "Zutto-0.1.3.zip", "/w/stable").Argv, " "): {"gh release download v0.1.3 -R gritse/zutto -p Zutto-0.1.3.zip -D /w/stable"},
		strings.Join(VerifyAttestation("/w/z.zip", "gritse/zutto", "gritse/zutto/.github/workflows/release.yml", "v0.1.3").Argv, " "): {
			"gh attestation verify /w/z.zip --repo gritse/zutto --signer-workflow gritse/zutto/.github/workflows/release.yml --source-ref refs/tags/v0.1.3"},
		strings.Join(RunWorkflow("gritse/zutto", "release.yml", "v0.1.4").Argv, " "): {"gh workflow run release.yml -R gritse/zutto --ref v0.1.4"},
		strings.Join(Promote("gritse/zutto", "v0.1.3").Argv, " "):                    {"gh release edit v0.1.3 -R gritse/zutto --prerelease=false --latest"},
		strings.Join(MakeLatest("gritse/zutto", "v0.1.2").Argv, " "):                 {"gh release edit v0.1.2 -R gritse/zutto --latest"},
		strings.Join(EditNotes("gritse/zutto", "v0.1.3", "/w/n.md").Argv, " "):       {"gh release edit v0.1.3 -R gritse/zutto --notes-file /w/n.md"},
	}

	for got, want := range cases {
		if got != want[0] {
			t.Errorf("\n got %s\nwant %s", got, want[0])
		}
	}

	if !RunWorkflow("a/b", "w", "t").Writes || !Promote("a/b", "t").Writes || !MakeLatest("a/b", "t").Writes || !EditNotes("a/b", "t", "f").Writes {
		t.Fatal("a command that writes is not marked")
	}

	if ListReleases("a/b").Writes || ViewRelease("a/b", "t").Writes || Download("a/b", "t", "n", "d").Writes || VerifyAttestation("f", "a/b", "w", "t").Writes {
		t.Fatal("a command that reads is marked as writing")
	}
}

func TestTheRealListOfReleasesIsRead(t *testing.T) {
	releases, err := ParseReleases(read(t, "release-list.json"))

	if err != nil {
		t.Fatal(err)
	}

	var kinds []string

	for _, r := range releases {
		kinds = append(kinds, r.TagName+" "+r.Kind())
	}

	want := []string{"v0.1.3 prerelease", "v0.1.2 release · latest", "v0.1.1 release", "v0.1 release"}

	if !reflect.DeepEqual(kinds, want) {
		t.Fatal(kinds)
	}
}

func TestTheRealReleaseIsRead(t *testing.T) {
	view, err := ParseView(read(t, "release-view.json"))

	if err != nil {
		t.Fatal(err)
	}

	zip, ok := view.Asset("Zutto-0.1.3.zip")

	if !ok || zip.Size != 13688433 || view.TagName != "v0.1.3" || !view.IsPrerelease || len(view.Assets) != 4 {
		t.Fatalf("%+v", view)
	}

	if !strings.HasPrefix(view.Body, BuiltFrom) || NotesOf(view.Body) != "" {
		t.Fatalf("%q", view.Body)
	}
}

func TestARunOfAnOlderCommitOfTheTagIsNotItsRun(t *testing.T) {
	runs, err := ParseRuns(read(t, "run-list.json"))

	if err != nil {
		t.Fatal(err)
	}

	tagRun, ok := RunOf(runs, "v0.1.3", "13369d56d9f919991464a24748d9e623afc461a4")

	if !ok || tagRun.DatabaseID != 50110336549 || tagRun.State(time.Now()) != "done" {
		t.Fatalf("%+v", tagRun)
	}

	old, ok := RunOf(runs, "v0.1.3", "73ac5b993bc8dbb0021f708094b0f27e84a97b2f")

	if !ok || old.State(time.Now()) != "failed" {
		t.Fatalf("%+v", old)
	}

	if _, ok := RunOf(runs, "v0.1.3", "0000000000000000000000000000000000000000"); ok {
		t.Fatal("a run of another commit was taken")
	}

	if _, ok := RunOf(runs, "v0.1.2", "13369d56d9f919991464a24748d9e623afc461a4"); ok {
		t.Fatal("a run of another tag was taken")
	}
}

func TestRunStates(t *testing.T) {
	now := time.Date(2026, 12, 17, 12, 10, 0, 0, time.UTC)
	cases := map[Run]string{
		{Status: "queued"}: "queued",
		{Status: "in_progress", CreatedAt: now.Add(-4*time.Minute - 10*time.Second)}: "building 4m",
		{Status: "completed", Conclusion: "success"}:                                 "done",
		{Status: "completed", Conclusion: "failure"}:                                 "failed",
		{Status: "completed", Conclusion: "cancelled"}:                               "cancelled",
	}

	for r, want := range cases {
		if got := r.State(now); got != want {
			t.Errorf("%+v: %q, want %q", r, got, want)
		}
	}
}

func TestNotesAreTheBodyAboveBuiltFrom(t *testing.T) {
	cases := map[string]string{
		"Built from abc by [this run](u).\n":               "",
		"Two lines\nof notes.\n\nBuilt from abc by run.\n": "Two lines\nof notes.",
		"Notes alone, no build text.\n":                    "Notes alone, no build text.",
		"Not Built from here\nBuilt from abc\n":            "Not Built from here",
		"Notes\r\n\r\nBuilt from abc\r\n":                  "Notes",
	}

	for body, want := range cases {
		if got := NotesOf(body); got != want {
			t.Errorf("%q: %q, want %q", body, got, want)
		}
	}
}

// The four cases of the Python tool's merge_notes.

func TestNotesGoAboveTheBuildsTextWithABlankLineBetween(t *testing.T) {
	if got := MergeNotes("New things.", "Built from abc by run.\n"); got != "New things.\n\nBuilt from abc by run.\n" {
		t.Fatalf("%q", got)
	}
}

func TestTrailingBlankLinesOfTheNotesAreOneBlankLine(t *testing.T) {
	if got := MergeNotes("New things.\n\n\n", "Built from abc by run.\n"); got != "New things.\n\nBuilt from abc by run.\n" {
		t.Fatalf("%q", got)
	}
}

func TestSecondNotesReplaceTheFirst(t *testing.T) {
	first := MergeNotes("First.", "Built from abc by run.\n")

	if got := MergeNotes("Second.", first); got != "Second.\n\nBuilt from abc by run.\n" {
		t.Fatalf("%q", got)
	}
}

func TestBodyWithoutTheBuildsTextIsKeptBelowTheNotes(t *testing.T) {
	if got := MergeNotes("Notes.", "Written by hand.\n"); got != "Notes.\n\nWritten by hand.\n" {
		t.Fatalf("%q", got)
	}
}

func TestNoNotesLeaveTheBuildsTextAlone(t *testing.T) {
	if got := MergeNotes("", "Old.\n\nBuilt from abc by run.\n"); got != "Built from abc by run.\n" {
		t.Fatalf("%q", got)
	}
}
