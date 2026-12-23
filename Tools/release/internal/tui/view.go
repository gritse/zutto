package tui

import (
	"fmt"
	"strings"

	tea "charm.land/bubbletea/v2"
	"charm.land/lipgloss/v2"

	"github.com/gritse/zutto/Tools/release/internal/board"
	"github.com/gritse/zutto/Tools/release/internal/ops"
	"github.com/gritse/zutto/Tools/release/internal/repo"
	"github.com/gritse/zutto/Tools/release/internal/run"
)

var (
	headerStyle   = lipgloss.NewStyle().Bold(true)
	loudStyle     = lipgloss.NewStyle().Bold(true).Foreground(lipgloss.Color("0")).Background(lipgloss.Color("11"))
	tabStyle      = lipgloss.NewStyle().Reverse(true).Bold(true)
	selectedStyle = lipgloss.NewStyle().Reverse(true)
	dimStyle      = lipgloss.NewStyle().Faint(true)
	failStyle     = lipgloss.NewStyle().Foreground(lipgloss.Color("1"))
	goodStyle     = lipgloss.NewStyle().Foreground(lipgloss.Color("2"))
	titleStyle    = lipgloss.NewStyle().Bold(true).Underline(true)
	addStyle      = lipgloss.NewStyle().Foreground(lipgloss.Color("2"))
	removeStyle   = lipgloss.NewStyle().Foreground(lipgloss.Color("1"))
	pendingStyle  = loudStyle
	hintStyle     = lipgloss.NewStyle().Bold(true)
)

// View draws the screen from the model alone.
func (m Model) View() tea.View {
	view := tea.NewView(m.Content())
	view.AltScreen = true

	return view
}

// Content is the screen as text, with its styles.
func (m Model) Content() string {
	head := m.header()
	foot := []string{m.statusLine(), m.helpLine()}
	height := m.height - len(head) - len(foot)

	if height < 3 {
		height = 3
	}

	body := m.body(height)
	lines := append(head, fit(body, height)...)
	lines = append(lines, foot...)

	for index, line := range lines {
		lines[index] = clip(line, m.width)
	}

	return strings.Join(lines, "\n")
}

func (m Model) header() []string {
	s := m.snapshot
	title := "Zutto release · " + s.Settings.Repository

	if m.loaded {
		title += " · " + s.Branch + " " + orDash(repo.Short8(s.Head)) + " · " + orDash(s.Version)
	} else {
		title += " · reading…"
	}

	lines := []string{headerStyle.Render(title)}

	if s.Settings.Trial {
		lines = append(lines, loudStyle.Render(" TRIAL · "+s.Settings.Repository+" · settings "+s.Settings.File+" "))
	}

	if s.DryRun {
		lines = append(lines, loudStyle.Render(" DRY RUN · nothing is published "))
	}

	tabs := []string{" 1 Tags ", " 2 Appcast "}

	for index := range tabs {
		if Tab(index) == m.tab {
			tabs[index] = tabStyle.Render(tabs[index])
		}
	}

	return append(lines, strings.Join(tabs, " "), "")
}

func orDash(text string) string {
	if text == "" {
		return "—"
	}

	return text
}

func (m Model) body(height int) []string {
	switch m.panel {
	case ConfirmPanel:
		return m.confirmView(height)
	case ProgressPanel:
		return m.progressView()
	case ReportPanel:
		return m.reportView()
	case PickerPanel:
		return m.pickerView()
	case ReviewPanel:
		return m.reviewView(height)
	case HelpPanel:
		return helpView()
	case DetailsPanel:
		return m.detailsView()
	}

	if !m.loaded {
		return []string{m.spinner.View() + " Reading the checkout, both remotes and GitHub…"}
	}

	if m.tab == TagsTab {
		return m.tagsView(height)
	}

	return m.appcastView()
}

// The tags tab.

var columns = []struct {
	title string
	width int
}{{"Tag", 9}, {"Commit", 10}, {"On", 9}, {"Release", 22}, {"Run", 15}, {"Appcast", 8}}

func cells(values ...string) string {
	var b strings.Builder

	for index, value := range values {
		if index == len(values)-1 {
			b.WriteString(value)
		} else {
			b.WriteString(pad(value, columns[index].width))
		}
	}

	return strings.TrimRight(b.String(), " ")
}

func (m Model) tableHeight() int {
	return m.height - len(m.header()) - 2 - 1
}

func (m Model) tagsView(height int) []string {
	rows := board.Rows(m.snapshot)
	titles := make([]string, len(columns))

	for index, column := range columns {
		titles[index] = column.title
	}

	lines := []string{headerStyle.Render("  " + cells(titles...))}

	if len(rows) == 0 {
		return append(lines, "  No tags yet, and no version to propose: "+m.snapshot.VersionErr)
	}

	top := m.tagTop

	for index := top; index < len(rows) && index < top+height-1; index++ {
		row := rows[index]
		marker := "  "

		if index == m.tagCursor {
			marker = "> "
		}

		line := marker + cells(row.Tag, row.Commit, row.On, row.Release, row.Run, row.Appcast)

		switch {
		case index == m.tagCursor:
			line = selectedStyle.Render(pad(line, m.width))
		case row.Proposal || !row.Versioned:
			line = dimStyle.Render(line)
		case row.Differs:
			line = failStyle.Render(line)
		}

		lines = append(lines, line)
	}

	return lines
}

// The appcast tab.

func (m Model) appcastView() []string {
	s := m.snapshot
	lines := []string{
		"  Feed      " + s.Settings.Feed,
		"  gh-pages  " + pagesLine(s),
		"",
	}

	slots := []string{board.Stable, board.Beta}
	var rows [][]string

	for _, slot := range slots {
		rows = append(rows, append([]string{slot}, board.SlotCells(s, slot)...))
	}

	for index, row := range table(rows, 3, 10) {
		marker := "  "

		if index == m.slotCursor {
			marker = "> "
		}

		line := marker + row

		if index == m.slotCursor {
			line = selectedStyle.Render(pad(line, m.width))
		}

		lines = append(lines, line)
	}

	lines = append(lines, "")

	for _, flag := range board.Flags(s, m.pending) {
		lines = append(lines, wrap("  ", flag, m.width)...)
	}

	for _, warning := range m.warnings {
		lines = append(lines, wrap("  ", warning, m.width)...)
	}

	if pending := board.PendingLines(s, m.pending); len(pending) > 0 {
		lines = append(lines, "")

		for index, line := range pending {
			indent := "           "

			if index == 0 {
				indent, line = "  ", "Pending: "+line
			}

			lines = append(lines, indent+pendingStyle.Render(line))
		}

		lines = append(lines, "           "+hintStyle.Render(m.pendingHint()))

		for _, said := range m.said {
			lines = append(lines, wrap("           ", said, m.width)...)
		}
	}

	return lines
}

// pendingHint is the keys that take a pending change on, under it.
func (m Model) pendingHint() string {
	keys := []string{"a check and apply"}

	if slot := m.slotName(); m.pending.Of(slot).Set {
		keys = append(keys, "z undo "+slot)
	}

	return strings.Join(keys, " · ")
}

func pagesLine(s ops.Snapshot) string {
	if s.Pages.Err != "" {
		return "not known: " + s.Pages.Err
	}

	if s.Pages.Relation == repo.None {
		return "no gh-pages yet: the first Apply makes it"
	}

	where := func(sha string) string {
		if sha == "" {
			return "none"
		}

		return repo.Short8(sha)
	}

	line := "github " + where(s.Pages.GitHub) + " · origin " + where(s.Pages.Origin)

	if s.Pages.Relation != repo.Same {
		line += " · " + s.Pages.Relation.String()
	}

	if s.Pages.FeedErr != "" {
		line += " · " + s.Pages.FeedErr
	}

	return line
}

// The panels.

func (m Model) confirmView(height int) []string {
	lines := []string{titleStyle.Render(m.plan.Title), ""}

	for _, note := range m.plan.Notes {
		lines = append(lines, wrap("  ", note, m.width)...)
	}

	lines = append(lines, "", "It runs:")

	for _, command := range m.plan.Commands {
		lines = append(lines, commandLines(command, m.width)...)
	}

	if m.plan.Preview != "" {
		lines = append(lines, "", "The release's body:")

		for _, line := range strings.Split(strings.TrimRight(m.plan.Preview, "\n"), "\n") {
			lines = append(lines, "  │ "+line)
		}
	}

	return lines
}

func (m Model) progressView() []string {
	lines := []string{titleStyle.Render(m.working), ""}

	return append(lines, m.stepLines()...)
}

func (m Model) stepLines() []string {
	var lines []string

	for _, step := range m.steps {
		switch step.State {
		case ops.Running:
			lines = append(lines, m.spinner.View()+" "+step.Title)
		case ops.Done:
			line := goodStyle.Render("✓") + " " + step.Title

			if step.Detail != "" {
				line += dimStyle.Render("  " + step.Detail)
			}

			lines = append(lines, line)
		case ops.Failed:
			lines = append(lines, failStyle.Render("✗ "+step.Title))
			lines = append(lines, wrap("    ", step.Detail, m.width)...)
		}
	}

	return lines
}

func (m Model) reportView() []string {
	r := m.report
	title := r.Title

	if title == "" {
		title = m.working
	}

	lines := []string{titleStyle.Render(title), ""}
	lines = append(lines, m.stepLines()...)

	if len(m.steps) > 0 {
		lines = append(lines, "")
	}

	for _, line := range r.Lines {
		lines = append(lines, wrap("", line, m.width)...)
	}

	for _, remote := range r.Remotes {
		line := pad(remote.Remote, 8) + remote.Outcome.String()

		if remote.Detail != "" {
			line += " · " + remote.Detail
		}

		style := goodStyle

		if !remote.Outcome.Good() {
			style = failStyle
		}

		lines = append(lines, style.Render(clip(line, m.width)))
	}

	failure := r.Failure

	if failure == "" {
		failure = m.failure
	}

	if failure != "" {
		lines = append(lines, "")

		for _, line := range wrap("", failure, m.width) {
			lines = append(lines, failStyle.Render(line))
		}
	}

	return lines
}

func (m Model) pickerView() []string {
	lines := []string{titleStyle.Render("The " + m.picker.slot + " slot"), ""}
	var rows [][]string

	for _, option := range m.picker.options {
		tag := option.Tag

		if tag == "" {
			tag = "none"
		}

		row := []string{tag, option.Kind}

		if option.Refusal != "" {
			row = append(row, "— "+option.Refusal)
		}

		rows = append(rows, row)
	}

	for index, row := range table(rows, 2, 10, 20) {
		option := m.picker.options[index]
		marker := "  "

		if index == m.picker.cursor {
			marker = "> "
		}

		line := marker + row

		switch {
		case index == m.picker.cursor:
			line = selectedStyle.Render(pad(line, m.width))
		case option.Refusal != "":
			line = dimStyle.Render(line)
		}

		lines = append(lines, line)
	}

	return lines
}

func (m Model) reviewView(height int) []string {
	r := m.review
	lines := []string{titleStyle.Render(r.Plan.Title), ""}
	lines = append(lines, m.stepSummary())

	for _, warning := range r.Warnings {
		lines = append(lines, wrap("  ", warning, m.width)...)
	}

	if r.Case == ops.Nothing {
		return append(lines, "", "The feed and both remotes are as these slots make them.")
	}

	for _, note := range r.Plan.Notes {
		lines = append(lines, wrap("  ", note, m.width)...)
	}

	lines = append(lines, "", "It runs:")

	for _, command := range r.Plan.Commands {
		lines = append(lines, commandLines(command, m.width)...)
	}

	if r.Case == ops.Commit {
		lines = append(lines, "", "What changes:")
		diff := m.diff
		diff.SetHeight(max(height-len(lines), 3))
		diff.SetWidth(m.width)

		for _, line := range strings.Split(diff.View(), "\n") {
			switch {
			case strings.HasPrefix(line, "+") && !strings.HasPrefix(line, "+++"):
				line = addStyle.Render(line)
			case strings.HasPrefix(line, "-") && !strings.HasPrefix(line, "---"):
				line = removeStyle.Render(line)
			}

			lines = append(lines, line)
		}
	}

	return lines
}

func (m Model) stepSummary() string {
	return goodStyle.Render("✓ every check passed; the feed is signed and verified")
}

func (m *Model) sizeDiff() {
	m.diff.SetWidth(m.width)
	m.diff.SetHeight(max(m.height-20, 3))
}

func (m Model) detailsView() []string {
	d := m.details
	r := d.row
	repository := m.snapshot.Settings.Repository
	lines := []string{titleStyle.Render(r.Tag), ""}
	lines = append(lines, "Commit    "+orDash(r.Commit))
	lines = append(lines, "On        "+r.On+"   (L the checkout, O origin, G github; ! another object)")

	if r.HasRelease {
		lines = append(lines, "Release   "+r.Release+" · https://github.com/"+repository+"/releases/tag/"+r.Tag)
	} else if !r.Proposal {
		lines = append(lines, "Release   none")
	}

	if r.HasRun {
		lines = append(lines, "Run       "+r.Run+" · "+r.RunOf.URL)
	}

	if r.Appcast != "" {
		lines = append(lines, "Appcast   the "+r.Appcast+" slot")
	}

	if !r.HasRelease {
		return lines
	}

	switch {
	case d.failure != "":
		lines = append(lines, "", failStyle.Render(d.failure))
	case !d.loaded:
		lines = append(lines, "", m.spinner.View()+" reading the release…")
	default:
		lines = append(lines, "", "Assets:")

		for _, asset := range d.view.Assets {
			lines = append(lines, fmt.Sprintf("  %-44s %d bytes", asset.Name, asset.Size))
		}

		lines = append(lines, "", "Body:")

		for _, line := range strings.Split(strings.TrimRight(d.view.Body, "\n"), "\n") {
			lines = append(lines, "  │ "+line)
		}
	}

	return lines
}

func helpView() []string {
	return []string{
		titleStyle.Render("Keys"),
		"",
		"Everywhere   tab, 1, 2 tabs · r refresh · ? help · q quit · ctrl+c stops what runs",
		"Tags         ↑/↓ k/j pgup/pgdown home/end move · enter details",
		"             n new tag (first row: v and MARKETING_VERSION, signed, on main)",
		"             u push the tag to the remotes that lack it",
		"             w run the release workflow on the tag",
		"             p promote a prerelease to a full release, the latest",
		"             l make a full release the latest",
		"             e edit the release's notes in $EDITOR",
		"             d delete a tag that has no release, on both remotes and here",
		"Appcast      ↑/↓ slot · enter choose its release · x set it to none · z take the change back",
		"             a apply: every check, the signed feed and its diff; y publishes, esc discards",
		"",
		"A confirm lists every command that changes something before it runs.",
		"Pushes go to origin first, then github, and stop at the first that refuses.",
	}
}

// The two lines at the bottom.

func (m Model) statusLine() string {
	if m.status != "" {
		return m.status
	}

	if !m.loaded {
		return ""
	}

	s := m.snapshot

	for _, problem := range []string{s.URLErr, s.HeadErr, s.Origin.Err, s.GitHub.Err, s.ReleasesErr, s.RunsErr, s.VersionErr, s.Pages.Err, s.Pages.FeedErr, s.LocalErr} {
		if problem != "" {
			return failStyle.Render(problem)
		}
	}

	if len(s.Releases) >= 100 {
		return "the 100 newest releases"
	}

	return ""
}

func (m Model) helpLine() string {
	var keys []string

	switch {
	case m.busy && m.panel == ProgressPanel:
		keys = []string{"ctrl+c stop"}
	case m.busy:
		keys = []string{"reading…"}
	case m.panel == ConfirmPanel && m.snapshot.DryRun:
		keys = []string{"dry run: nothing runs", "esc back"}
	case m.panel == ConfirmPanel:
		keys = []string{"y run it", "esc cancel"}
	case m.panel == ReviewPanel && m.review.Case == ops.Nothing:
		keys = []string{"esc back"}
	case m.panel == ReviewPanel && m.snapshot.DryRun:
		keys = []string{"↑/↓ scroll", "dry run: nothing is published", "esc back"}
	case m.panel == ReviewPanel:
		keys = []string{"↑/↓ scroll", "y publish", "esc discard"}
	case m.panel == PickerPanel:
		keys = []string{"↑/↓ move", "enter choose", "esc back"}
	case m.panel != NoPanel:
		keys = []string{"any key closes"}
	case !m.loaded:
		keys = []string{"q quit"}
	case m.tab == TagsTab:
		keys = append(keys, "↑/↓ move")
		rows := board.Rows(m.snapshot)

		if len(rows) > 0 {
			for _, kind := range board.Kinds {
				if _, why := board.Check(m.snapshot, rows[m.tagCursor], kind); why == "" {
					keys = append(keys, kind.Key()+" "+kind.Label())
				}
			}

			keys = append(keys, "enter details")
		}

		keys = append(keys, "r refresh", "tab appcast", "? help", "q quit")
	default:
		keys = []string{"↑/↓ slot", "enter choose", "x none"}

		if m.pending.Of(m.slotName()).Set {
			keys = append(keys, "z undo")
		}

		keys = append(keys, "a apply", "r refresh", "tab tags", "? help", "q quit")
	}

	return dimStyle.Render(strings.Join(keys, " · "))
}

// Text helpers. Widths are of what shows, not of bytes.

func pad(text string, width int) string {
	if gap := width - lipgloss.Width(text); gap > 0 {
		return text + strings.Repeat(" ", gap)
	}

	return text + " "
}

// table lines up rows of cells: each column but the last is as wide as its widest
// cell and the gap, and never narrower than its least width, if one is given.
func table(rows [][]string, gap int, least ...int) []string {
	var widths []int

	for _, row := range rows {
		for index, cell := range row[:max(len(row)-1, 0)] {
			if index == len(widths) {
				widths = append(widths, 0)
			}

			widths[index] = max(widths[index], lipgloss.Width(cell)+gap)
		}
	}

	for index := range widths {
		if index < len(least) {
			widths[index] = max(widths[index], least[index])
		}
	}

	lines := make([]string, len(rows))

	for index, row := range rows {
		var b strings.Builder

		for column, cell := range row {
			if column < len(row)-1 {
				cell = pad(cell, widths[column])
			}

			b.WriteString(cell)
		}

		lines[index] = strings.TrimRight(b.String(), " ")
	}

	return lines
}

func clip(line string, width int) string {
	if width <= 0 || lipgloss.Width(line) <= width {
		return line
	}

	return truncate(line, width)
}

func fit(lines []string, height int) []string {
	if len(lines) > height {
		return lines[:height]
	}

	for len(lines) < height {
		lines = append(lines, "")
	}

	return lines
}

// commandLines is a command as its argument list, its continuation indented more.
func commandLines(command run.Command, width int) []string {
	lines := wrap("    ", command.String(), width)

	if len(lines) > 0 {
		lines[0] = "  " + strings.TrimPrefix(lines[0], "    ")
	}

	return lines
}

// wrap breaks text into lines of the width, each led by the indent.
func wrap(indent, text string, width int) []string {
	room := width - lipgloss.Width(indent)

	if room < 20 {
		room = 20
	}

	var lines []string

	for _, paragraph := range strings.Split(text, "\n") {
		line := ""

		for _, word := range strings.Fields(paragraph) {
			for lipgloss.Width(word) > room {
				if line != "" {
					lines = append(lines, indent+line)
					line = ""
				}

				lines = append(lines, indent+string([]rune(word)[:room]))
				word = string([]rune(word)[room:])
			}

			switch {
			case line == "":
				line = word
			case lipgloss.Width(line)+1+lipgloss.Width(word) <= room:
				line += " " + word
			default:
				lines = append(lines, indent+line)
				line = word
			}
		}

		lines = append(lines, indent+line)
	}

	return lines
}
