package tui

import (
	"errors"
	"flag"
	"fmt"
	"os"
	"path/filepath"
	"regexp"
	"strings"
	"testing"

	tea "charm.land/bubbletea/v2"
	"charm.land/lipgloss/v2"

	"github.com/gritse/zutto/Tools/release/internal/appcast"
	"github.com/gritse/zutto/Tools/release/internal/board"
	"github.com/gritse/zutto/Tools/release/internal/fakes/snapshot"
	"github.com/gritse/zutto/Tools/release/internal/github"
	"github.com/gritse/zutto/Tools/release/internal/ops"
	"github.com/gritse/zutto/Tools/release/internal/repo"
	"github.com/gritse/zutto/Tools/release/internal/run"
	"github.com/gritse/zutto/Tools/release/internal/settings"
)

var update = flag.Bool("update", false, "rewrite the golden screens")

// fakeEffects records what the model asked for and starts nothing.
type fakeEffects struct {
	asked []string
}

func (f *fakeEffects) record(format string, arguments ...any) tea.Cmd {
	f.asked = append(f.asked, fmt.Sprintf(format, arguments...))

	return nil
}

func (f *fakeEffects) Load() tea.Cmd { return f.record("load") }
func (f *fakeEffects) Plan(a board.Action) tea.Cmd {
	return f.record("plan %s %s", a.Kind.Key(), a.Tag)
}
func (f *fakeEffects) Do(token any) tea.Cmd { return f.record("do %v", token) }
func (f *fakeEffects) Prepare(stable, beta string) tea.Cmd {
	return f.record("prepare stable=%s beta=%s", stable, beta)
}
func (f *fakeEffects) Publish(r ops.Review) tea.Cmd { return f.record("publish %s", r.Plan.Title) }
func (f *fakeEffects) Discard(token any) tea.Cmd    { return f.record("discard") }
func (f *fakeEffects) Details(tag string) tea.Cmd   { return f.record("details %s", tag) }
func (f *fakeEffects) Cancel() tea.Cmd              { return f.record("cancel") }

func loaded(t *testing.T, s ops.Snapshot) (Model, *fakeEffects) {
	t.Helper()

	effects := &fakeEffects{}
	m := New(effects)
	m = step(m, tea.WindowSizeMsg{Width: 100, Height: 30})
	m = step(m, loadedMsg{snapshot: s})
	effects.asked = nil

	return m, effects
}

func step(m Model, msg tea.Msg) Model {
	next, _ := m.Update(msg)

	return next.(Model)
}

func press(m Model, keys ...string) Model {
	for _, key := range keys {
		m = step(m, keyMsg(key))
	}

	return m
}

func keyMsg(key string) tea.KeyPressMsg {
	switch key {
	case "enter":
		return tea.KeyPressMsg{Code: tea.KeyEnter}
	case "esc":
		return tea.KeyPressMsg{Code: tea.KeyEscape}
	case "tab":
		return tea.KeyPressMsg{Code: tea.KeyTab}
	case "up":
		return tea.KeyPressMsg{Code: tea.KeyUp}
	case "down":
		return tea.KeyPressMsg{Code: tea.KeyDown}
	case "ctrl+c":
		return tea.KeyPressMsg{Code: 'c', Mod: tea.ModCtrl}
	}

	return tea.KeyPressMsg{Code: rune(key[0]), Text: key}
}

var ansi = regexp.MustCompile(`\x1b\[[0-9;:?]*[ -/]*[@-~]|\x1b\][^\x07]*(\x07|\x1b\\)`)

func screen(m Model) string {
	lines := strings.Split(ansi.ReplaceAllString(m.View().Content, ""), "\n")

	for index, line := range lines {
		lines[index] = strings.TrimRight(line, " ")
	}

	return strings.Join(lines, "\n") + "\n"
}

func golden(t *testing.T, name string, m Model) {
	t.Helper()

	path := filepath.Join("testdata", name+".golden")
	got := screen(m)

	if *update {
		os.MkdirAll("testdata", 0o755)
		os.WriteFile(path, []byte(got), 0o644)

		return
	}

	want, err := os.ReadFile(path)

	if err != nil {
		t.Fatalf("%v (run with -update)", err)
	}

	if got != string(want) {
		t.Fatalf("the screen %s changed (run with -update to accept):\n%s", name, got)
	}

	if lines := strings.Count(got, "\n"); lines != 30 {
		t.Fatalf("%s has %d lines, not 30", name, lines)
	}
}

func asked(t *testing.T, f *fakeEffects, want ...string) {
	t.Helper()

	if strings.Join(f.asked, "|") != strings.Join(want, "|") {
		t.Fatalf("asked %q, want %q", f.asked, want)
	}
}

// The golden screens.

func TestScreenTags(t *testing.T) {
	m, _ := loaded(t, snapshot.Today())
	golden(t, "tags", m)
}

func TestScreenTagsOnARelease(t *testing.T) {
	m, _ := loaded(t, snapshot.Today())
	golden(t, "tags-v0.1.3", press(m, "down", "down", "down"))
}

func newTagPlan() ops.Plan {
	return ops.Plan{
		Title: "Tag v0.1.4 on 13369d56 and push it to origin and github",
		Commands: []run.Command{
			repo.MakeTag("/Users/maintainer/zutto", "v0.1.4", "0.1.4", snapshot.Head),
			repo.PushTag("/Users/maintainer/zutto", "origin", "v0.1.4"),
			repo.PushTag("/Users/maintainer/zutto", "github", "v0.1.4"),
		},
		Notes: []string{"The tag is signed: git may ask for the signing key's passphrase.", "Pushed to origin first; github is not tried when origin does not take it."},
	}
}

func TestScreenConfirm(t *testing.T) {
	m, _ := loaded(t, snapshot.Today())
	m = press(m, "n")
	m = step(m, plannedMsg{plan: newTagPlan(), token: "token"})
	golden(t, "confirm", m)
}

func TestScreenProgress(t *testing.T) {
	m, _ := loaded(t, snapshot.Today())
	m = press(m, "2", "down", "a")

	for _, s := range []ops.Step{
		{Title: "Find the tools", State: ops.Running}, {Title: "Find the tools", State: ops.Done, Detail: "/Users/maintainer/Library/Developer/Xcode/DerivedData/Zutto-abc/SourcePackages/artifacts/sparkle/Sparkle/bin"},
		{Title: "Read the signing key's public half", State: ops.Running}, {Title: "Read the signing key's public half", State: ops.Done},
		{Title: "beta v0.1.3: download Zutto-0.1.3.zip", State: ops.Running},
	} {
		m = step(m, stepMsg{step: s})
	}

	golden(t, "progress", m)
}

func TestScreenAppcast(t *testing.T) {
	m, _ := loaded(t, snapshot.Today())
	m = press(m, "2", "down", "enter", "down", "enter")
	golden(t, "appcast", m)
}

func TestScreenPicker(t *testing.T) {
	m, _ := loaded(t, snapshot.Today())
	golden(t, "picker", press(m, "2", "enter"))
}

func TestScreenReview(t *testing.T) {
	m, _ := loaded(t, snapshot.Today())
	m = press(m, "2", "down", "enter", "down", "enter", "a")
	m = step(m, stepMsg{step: ops.Step{Title: "Find the tools", State: ops.Done}})
	cache := "/Users/maintainer/Library/Caches/zutto-release/gh-pages"
	m = step(m, preparedMsg{review: ops.Review{
		Beta: "v0.1.3", Case: ops.Commit, Message: "Roll out Zutto 0.1.3 to beta",
		Diff: "--- gh-pages e90c1315\n+++ new\n@@ -4,6 +4,20 @@\n     <title>Zutto</title>\n     <sparkle:bundleIdentifier>com.secfolder.Zutto</sparkle:bundleIdentifier>\n     <item>\n+      <title>Zutto 0.1.3</title>\n+      <sparkle:channel>beta</sparkle:channel>\n+    </item>\n+    <item>\n       <title>Zutto 0.1.2</title>\n",
		Plan: ops.Plan{Title: "Roll out Zutto 0.1.3 to beta", Commands: []run.Command{
			repo.Commit(cache, "Roll out Zutto 0.1.3 to beta"),
			repo.PushPages(cache, "https://example.com/zutto.git", "refs/heads/gh-pages"),
			repo.PushPages(cache, "git@github.com:gritse/zutto.git", "refs/heads/gh-pages"),
		}, Notes: []string{"The commit is signed: git may ask for the signing key's passphrase."}},
	}})
	golden(t, "review", m)
}

func TestScreenTrial(t *testing.T) {
	s := snapshot.Today()
	s.Settings = settings.Settings{Repository: "example/zutto-trial", Feed: "https://example.github.io/zutto-trial/appcast.xml", Branch: "main", Trial: true, File: "/Users/maintainer/trial/settings.json"}
	s.Pages = ops.PagesState{Pages: repo.Pages{Relation: repo.None}}
	s.Releases, s.Runs = nil, nil
	m, _ := loaded(t, s)
	golden(t, "trial", m)
}

func TestScreenARemoteThatCannotBeReached(t *testing.T) {
	s := snapshot.Today()
	s.GitHub = ops.RemoteState{Name: "github", Err: "github cannot be reached: ssh: connect to host github.com port 22: Network is unreachable"}
	s.Pages = ops.PagesState{Err: "gh-pages is not known: a remote cannot be reached"}
	m, _ := loaded(t, s)
	golden(t, "unreachable", m)
}

func TestScreenDryRunConfirm(t *testing.T) {
	s := snapshot.Today()
	s.DryRun = true
	m, _ := loaded(t, s)
	m = press(m, "n")
	m = step(m, plannedMsg{plan: newTagPlan(), token: "token"})
	golden(t, "dry-run-confirm", m)
}

// Columns line up.

// column is where text starts on the screen's line that holds it, in what shows.
func column(t *testing.T, screen, holding, text string) int {
	t.Helper()

	for _, line := range strings.Split(screen, "\n") {
		if !strings.Contains(line, holding) {
			continue
		}

		if index := strings.Index(line, text); index >= 0 {
			return lipgloss.Width(line[:index])
		}
	}

	t.Fatalf("no line holds %q and %q in\n%s", holding, text, screen)

	return -1
}

func TestTheSlotRowsLineUpTheirColumns(t *testing.T) {
	s := snapshot.Today()
	stable := s.Pages.Feed.Entries[0]
	beta := appcast.Entry{Version: "0.1.3", Build: 12, Beta: true, Date: "Thu, 17 Dec 2026 09:00:00 +0000"}
	s.Pages.Feed.Entries = []appcast.Entry{stable, beta}
	m, _ := loaded(t, s)
	got := screen(press(m, "2"))

	for _, text := range []string{"v0.1.", "build ", "since "} {
		if a, b := column(t, got, "stable ", text), column(t, got, "beta ", text); a != b {
			t.Errorf("%q is at %d for stable and %d for beta:\n%s", text, a, b, got)
		}
	}

	if a, b := column(t, got, "stable ", "release · latest"), column(t, got, "beta ", "prerelease"); a != b {
		t.Errorf("the kinds are at %d and %d:\n%s", a, b, got)
	}

	s.Pages.Feed.Entries = []appcast.Entry{stable, {Version: "0.1.20", Build: 30, Beta: true, Date: beta.Date}}
	m, _ = loaded(t, s)
	got = screen(press(m, "2"))

	if a, b := column(t, got, "stable ", "since "), column(t, got, "beta ", "since "); a != b {
		t.Errorf("since is at %d for stable and %d for a beta with no release:\n%s", a, b, got)
	}

	s.Pages.Feed.Entries = []appcast.Entry{beta}
	m, _ = loaded(t, s)
	got = screen(press(m, "2"))

	if a, b := column(t, got, "stable ", "none"), column(t, got, "beta ", "v0.1.3"); a != b {
		t.Errorf("none is at %d, the beta's tag at %d:\n%s", a, b, got)
	}
}

func TestThePickerLinesUpALongTagAndALongKind(t *testing.T) {
	s := snapshot.Today()
	s.Releases = append(s.Releases, github.Release{TagName: "v0.1-before-the-rename", Name: "Zutto before"})
	m, _ := loaded(t, s)
	m = press(m, "2", "down", "enter")
	got := screen(m)

	if a, b := column(t, got, "v0.1-before-the-rename", "release"), column(t, got, "v0.1.1 ", "release"); a != b {
		t.Errorf("the kinds are at %d and %d:\n%s", a, b, got)
	}

	if a, b := column(t, got, "v0.1-before-the-rename", "— "), column(t, got, "v0.1.2 ", "— "); a != b {
		t.Errorf("the refusals are at %d and %d:\n%s", a, b, got)
	}

	m.picker.options = []board.Option{
		{Tag: "", Kind: "no entry"},
		{Tag: "v0.1.3", Kind: "a kind that is wider than its column", Refusal: "one reason"},
		{Tag: "v0.1.2", Kind: "release", Refusal: "another reason"},
	}
	got = screen(m)

	if a, b := column(t, got, "v0.1.3", "— "), column(t, got, "v0.1.2", "— "); a != b {
		t.Errorf("the refusals are at %d and %d:\n%s", a, b, got)
	}
}

func TestThePendingChangeStandsOutAndSaysTheNextKeys(t *testing.T) {
	m, _ := loaded(t, snapshot.Today())
	m = press(m, "2", "down", "enter", "down", "enter")

	if content := m.Content(); !strings.Contains(content, pendingStyle.Render("Pending: beta none -> v0.1.3")) {
		t.Fatalf("the pending line is not in its style:\n%q", content)
	}

	if got := screen(m); !strings.Contains(got, "  Pending: beta none -> v0.1.3\n           a check and apply · z undo beta\n") {
		t.Fatalf("the keys are not under the pending line:\n%s", got)
	}

	if got := screen(press(m, "up")); !strings.Contains(got, "  Pending: beta none -> v0.1.3\n           a check and apply\n") {
		t.Fatalf("z is offered for a slot with no change:\n%s", got)
	}

	if got := screen(press(m, "z")); strings.Contains(got, "Pending") || strings.Contains(got, "a check and apply") {
		t.Fatalf("the pending line stays after z:\n%s", got)
	}
}

// Update against fake effects.

func TestEachKeyOnEachKindOfRowAsksForTheRightEffectOrSaysWhy(t *testing.T) {
	cases := []struct {
		down   int
		key    string
		asks   string
		status string
	}{
		{0, "n", "plan n v0.1.4", ""},
		{0, "w", "", "w: v0.1.4 is not tagged yet: n makes it"},
		{1, "u", "plan u v0.3", ""},
		{1, "w", "", "w: v0.3 is not on github: push it first (u)"},
		{3, "p", "plan p v0.1.3", ""},
		{3, "e", "plan e v0.1.3", ""},
		{3, "w", "", "w: v0.1.3 has a release already"},
		{3, "n", "", "n: a new tag is made on the first row, v0.1.4"},
		{4, "l", "", "l: v0.1.2 is the latest already"},
		{5, "l", "plan l v0.1.1", ""},
	}

	for _, c := range cases {
		m, effects := loaded(t, snapshot.Today())

		for range c.down {
			m = press(m, "j")
		}

		m = press(m, c.key)

		if c.asks == "" {
			asked(t, effects)

			if m.status != c.status || m.panel != NoPanel {
				t.Errorf("%s on row %d: %q", c.key, c.down, m.status)
			}

			continue
		}

		asked(t, effects, c.asks)

		if m.panel != ProgressPanel || !m.busy {
			t.Errorf("%s: panel %v busy %v", c.key, m.panel, m.busy)
		}
	}
}

func TestConfirmRunsThePlanOrDiscardsIt(t *testing.T) {
	m, effects := loaded(t, snapshot.Today())
	m = press(m, "n")
	m = step(m, plannedMsg{plan: newTagPlan(), token: "token"})
	m = press(m, "y")
	asked(t, effects, "plan n v0.1.4", "do token")

	if m.panel != ProgressPanel {
		t.Fatal(m.panel)
	}

	m = step(m, doneMsg{report: ops.Report{Title: "t", Done: true}})

	if m.panel != ReportPanel || m.busy {
		t.Fatal(m.panel)
	}

	m = press(m, "x")
	asked(t, effects, "plan n v0.1.4", "do token", "load")

	m, effects = loaded(t, snapshot.Today())
	m = press(m, "n")
	m = step(m, plannedMsg{plan: newTagPlan(), token: "token"})
	m = press(m, "esc")
	asked(t, effects, "plan n v0.1.4", "discard")

	if m.panel != NoPanel || m.status != "Nothing was done." {
		t.Fatal(m.panel, m.status)
	}
}

func TestAYesInADryRunAsksForNothing(t *testing.T) {
	s := snapshot.Today()
	s.DryRun = true
	m, effects := loaded(t, s)
	m = press(m, "n")
	m = step(m, plannedMsg{plan: newTagPlan(), token: "token"})
	m = press(m, "y")
	asked(t, effects, "plan n v0.1.4")

	if m.panel != ConfirmPanel || !strings.Contains(m.status, "Dry run") {
		t.Fatal(m.panel, m.status)
	}

	m = press(m, "esc", "2", "a")
	m = step(m, preparedMsg{review: ops.Review{Case: ops.Commit, Plan: ops.Plan{Title: "x"}}})
	m = press(m, "y")
	asked(t, effects, "plan n v0.1.4", "discard", "prepare stable=v0.1.2 beta=")

	if m.panel != ReviewPanel {
		t.Fatal(m.panel)
	}
}

func TestARefusedPlanIsSaidInTheStatusLine(t *testing.T) {
	m, _ := loaded(t, snapshot.Today())
	m = press(m, "n")
	m = step(m, plannedMsg{err: ops.Failure{Text: "main is 13369d5 here, 73ac5b9 on origin, 13369d5 on github"}})

	if m.panel != NoPanel || !strings.Contains(m.status, "73ac5b9 on origin") {
		t.Fatal(m.panel, m.status)
	}
}

func TestAFailedPrepareShowsItsSteps(t *testing.T) {
	m, _ := loaded(t, snapshot.Today())
	m = press(m, "2", "a")
	m = step(m, stepMsg{step: ops.Step{Title: "stable v0.1.2: verify the attestation", State: ops.Running}})
	m = step(m, stepMsg{step: ops.Step{Title: "stable v0.1.2: verify the attestation", State: ops.Failed, Detail: "no attestation"}})
	m = step(m, preparedMsg{err: errors.New("Zutto-0.1.2.zip has no attestation that release.yml built it from v0.1.2")})

	if m.panel != ReportPanel || !strings.Contains(screen(m), "✗ stable v0.1.2: verify the attestation") || !strings.Contains(screen(m), "has no attestation") {
		t.Fatal(screen(m))
	}
}

func TestCtrlCWhileAnActionRunsCancelsIt(t *testing.T) {
	m, effects := loaded(t, snapshot.Today())
	m = press(m, "n", "ctrl+c")
	asked(t, effects, "plan n v0.1.4", "cancel")

	if !m.busy {
		t.Fatal("ctrl+c ended the screen's wait")
	}

	m = step(m, doneMsg{report: ops.Report{Interrupted: true, Failure: "Interrupted: nothing was published."}})

	if m.panel != ReportPanel || !strings.Contains(screen(m), "Interrupted: nothing was published.") {
		t.Fatal(screen(m))
	}
}

func TestQuitIsRefusedWhileAnActionRuns(t *testing.T) {
	m, _ := loaded(t, snapshot.Today())
	m = press(m, "n")
	_, cmd := m.Update(keyMsg("q"))

	if cmd != nil {
		t.Fatal("q quits while an action runs")
	}

	m = step(m, plannedMsg{err: errors.New("x")})
	_, cmd = m.Update(keyMsg("q"))

	if cmd == nil {
		t.Fatal("q does not quit")
	}
}

func TestTheAppcastKeys(t *testing.T) {
	m, effects := loaded(t, snapshot.Today())
	m = press(m, "2", "enter")

	if m.panel != PickerPanel || m.picker.slot != "stable" {
		t.Fatal(m.panel, m.picker.slot)
	}

	m = press(m, "down", "enter") // v0.1.3, a prerelease

	if m.panel != PickerPanel || m.status != "v0.1.3: a prerelease: promote it in Tags first" {
		t.Fatal(m.status)
	}

	m = press(m, "esc", "down", "enter", "down", "enter") // beta <- v0.1.3

	if got := board.PendingLines(m.snapshot, m.pending); strings.Join(got, "") != "beta none -> v0.1.3" {
		t.Fatal(got)
	}

	m = press(m, "z")

	if m.pending.Any() {
		t.Fatal(m.pending)
	}

	m = press(m, "x", "a")
	asked(t, effects, "prepare stable=v0.1.2 beta=")

	m = step(m, preparedMsg{review: ops.Review{Case: ops.Nothing, Plan: ops.Plan{Title: "Nothing to apply."}}})
	m = press(m, "y")
	asked(t, effects, "prepare stable=v0.1.2 beta=")
	m = press(m, "esc")
	asked(t, effects, "prepare stable=v0.1.2 beta=", "discard")
}

func TestPublishingAReviewAndTheReportClearTheSlots(t *testing.T) {
	m, effects := loaded(t, snapshot.Today())
	m = press(m, "2", "down", "enter", "down", "enter", "a")
	m = step(m, preparedMsg{review: ops.Review{Case: ops.Commit, Plan: ops.Plan{Title: "Roll out Zutto 0.1.3 to beta"}}})
	m = press(m, "y")
	asked(t, effects, "prepare stable=v0.1.2 beta=v0.1.3", "publish Roll out Zutto 0.1.3 to beta")
	m = step(m, doneMsg{report: ops.Report{Done: true}})

	if m.pending.Any() || m.panel != ReportPanel {
		t.Fatal(m.pending, m.panel)
	}
}

func TestTabsAndHelp(t *testing.T) {
	m, _ := loaded(t, snapshot.Today())

	if m = press(m, "tab"); m.tab != AppcastTab {
		t.Fatal(m.tab)
	}

	if m = press(m, "1"); m.tab != TagsTab {
		t.Fatal(m.tab)
	}

	if m = press(m, "?"); m.panel != HelpPanel {
		t.Fatal(m.panel)
	}

	if m = press(m, "x"); m.panel != NoPanel {
		t.Fatal(m.panel)
	}
}

func TestTheHelpLineListsOnlyTheKeysThatDoSomething(t *testing.T) {
	m, _ := loaded(t, snapshot.Today())
	last := func(m Model) string {
		lines := strings.Split(strings.TrimRight(screen(m), "\n"), "\n")

		return lines[len(lines)-1]
	}

	if got := last(m); !strings.Contains(got, "n new tag") || strings.Contains(got, "w run workflow") || strings.Contains(got, "p promote") {
		t.Fatal(got)
	}

	if got := last(press(m, "j", "j", "j")); !strings.Contains(got, "p promote") || !strings.Contains(got, "e edit notes") || strings.Contains(got, "n new tag") {
		t.Fatal(got)
	}
}

func TestANarrowWindowCutsLinesAndKeepsTheHeight(t *testing.T) {
	m, _ := loaded(t, snapshot.Today())
	m = step(m, tea.WindowSizeMsg{Width: 40, Height: 12})

	lines := strings.Split(strings.TrimRight(screen(m), "\n"), "\n")

	if len(lines) != 12 {
		t.Fatalf("%d lines", len(lines))
	}

	for _, line := range lines {
		if len([]rune(line)) > 40 {
			t.Fatalf("%q is wider than 40", line)
		}
	}
}

func TestTheCursorScrollsTheTable(t *testing.T) {
	s := snapshot.Today()

	for index := range 30 {
		s.Local = append(s.Local, repo.LocalTag{Name: fmt.Sprintf("old-%02d", index), Object: "x", Commit: "x"})
	}

	m, _ := loaded(t, s)
	m = press(m, "end")

	if !strings.Contains(screen(m), "> old-29") {
		t.Fatal(screen(m))
	}
}

func TestLendingTheTerminalRunsTheProgramThroughTheModel(t *testing.T) {
	m, _ := loaded(t, snapshot.Today())
	_, cmd := m.Update(lendMsg{done: make(chan error, 1)})

	if cmd == nil {
		t.Fatal("no command to lend the terminal")
	}
}

func TestDDeletesATagWithoutAReleaseAfterAYes(t *testing.T) {
	m, effects := loaded(t, snapshot.Tagged())

	if !strings.Contains(screen(m), "d delete tag") {
		t.Fatal(screen(m))
	}

	m = press(m, "d")
	asked(t, effects, "plan d v0.3")
	m = step(m, plannedMsg{plan: ops.Plan{Title: "Delete v0.3 from the checkout", Commands: []run.Command{repo.DeleteTag("/r", "v0.3")}}, token: "token"})
	press(m, "y")
	asked(t, effects, "plan d v0.3", "do token")

	// One that has a release says why not, and asks for nothing.
	m, effects = loaded(t, snapshot.Today())
	m = press(m, "down", "down", "down", "d")
	asked(t, effects)

	if !strings.Contains(screen(m), "d: v0.1.3 has a release: only a tag without one is deleted") {
		t.Fatal(screen(m))
	}
}
