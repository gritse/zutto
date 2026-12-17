package tui

import (
	"charm.land/bubbles/v2/spinner"
	tea "charm.land/bubbletea/v2"

	"github.com/gritse/zutto/Tools/release/internal/board"
	"github.com/gritse/zutto/Tools/release/internal/ops"
)

// Update handles a message.
func (m Model) Update(msg tea.Msg) (tea.Model, tea.Cmd) {
	switch msg := msg.(type) {
	case tea.WindowSizeMsg:
		m.width, m.height = msg.Width, msg.Height
		m.sizeDiff()

		return m, nil
	case spinner.TickMsg:
		var cmd tea.Cmd
		m.spinner, cmd = m.spinner.Update(msg)

		return m, cmd
	case lendMsg:
		done := msg.done

		return m, tea.ExecProcess(msg.cmd, func(err error) tea.Msg {
			done <- err

			return nil
		})
	case loadedMsg:
		m.snapshot, m.loaded, m.busy = msg.snapshot, true, false
		m.clampCursor()

		return m, nil
	case stepMsg:
		m.steps = addStep(m.steps, msg.step)

		return m, nil
	case plannedMsg:
		m.busy = false

		if msg.err != nil {
			if ops.Interrupted(msg.err) {
				m.panel, m.status = NoPanel, "Interrupted: nothing was done."

				return m, nil
			}

			if failed(m.steps) {
				m.panel, m.report, m.failure = ReportPanel, ops.Report{Title: m.working}, msg.err.Error()

				return m, nil
			}

			m.panel, m.status = NoPanel, msg.err.Error()

			return m, nil
		}

		m.panel, m.plan, m.token = ConfirmPanel, msg.plan, msg.token

		return m, nil
	case preparedMsg:
		m.busy = false

		if msg.err != nil {
			m.panel, m.report = ReportPanel, ops.Report{Title: "Apply"}
			m.failure = msg.err.Error()

			if ops.Interrupted(msg.err) {
				m.failure = "Interrupted: nothing was published."
			}

			return m, nil
		}

		m.panel, m.review, m.warnings = ReviewPanel, msg.review, msg.review.Warnings
		m.diff.SetContent(msg.review.Diff)
		m.diff.GotoTop()
		m.sizeDiff()

		return m, nil
	case doneMsg:
		m.busy = false
		m.panel, m.report, m.failure = ReportPanel, msg.report, ""

		if msg.report.Done && m.tab == AppcastTab {
			m.pending, m.said = board.Pending{}, nil
		}

		return m, nil
	case detailsMsg:
		if m.panel == DetailsPanel && m.details.row.Tag == msg.tag {
			m.details.loaded, m.details.view = true, msg.view

			if msg.err != nil {
				m.details.failure = msg.err.Error()
			}
		}

		return m, nil
	case tea.KeyPressMsg:
		return m.key(msg.String())
	}

	return m, nil
}

func addStep(steps []ops.Step, step ops.Step) []ops.Step {
	if step.State != ops.Running && len(steps) > 0 && steps[len(steps)-1].Title == step.Title && steps[len(steps)-1].State == ops.Running {
		steps[len(steps)-1] = step

		return steps
	}

	return append(steps, step)
}

func failed(steps []ops.Step) bool {
	for _, step := range steps {
		if step.State == ops.Failed {
			return true
		}
	}

	return false
}

// start is an effect that runs with the progress panel.
func (m Model) start(title string, cmd tea.Cmd) (tea.Model, tea.Cmd) {
	m.busy, m.working, m.steps, m.status, m.failure = true, title, nil, "", ""
	m.panel = ProgressPanel

	return m, tea.Batch(cmd, m.spinner.Tick)
}

func (m Model) refresh() (tea.Model, tea.Cmd) {
	m.busy, m.status = true, ""

	return m, tea.Batch(m.effects.Load(), m.spinner.Tick)
}

func (m Model) key(key string) (tea.Model, tea.Cmd) {
	if m.busy {
		if key == "ctrl+c" && m.panel == ProgressPanel {
			m.status = "Stopping…"

			return m, m.effects.Cancel()
		}

		return m, nil
	}

	switch m.panel {
	case ConfirmPanel:
		return m.confirmKey(key)
	case ReviewPanel:
		return m.reviewKey(key)
	case PickerPanel:
		return m.pickerKey(key)
	case ReportPanel:
		m.panel, m.steps, m.failure = NoPanel, nil, ""

		return m.refresh()
	case HelpPanel, DetailsPanel, ProgressPanel:
		m.panel = NoPanel

		return m, nil
	}

	switch key {
	case "q", "ctrl+c":
		return m, tea.Quit
	case "tab", "shift+tab":
		m.tab = 1 - m.tab
		m.status = ""

		return m, nil
	case "1":
		m.tab, m.status = TagsTab, ""

		return m, nil
	case "2":
		m.tab, m.status = AppcastTab, ""

		return m, nil
	case "r":
		return m.refresh()
	case "?":
		m.panel = HelpPanel

		return m, nil
	}

	if !m.loaded {
		return m, nil
	}

	if m.tab == TagsTab {
		return m.tagsKey(key)
	}

	return m.appcastKey(key)
}

func (m Model) tagsKey(key string) (tea.Model, tea.Cmd) {
	rows := board.Rows(m.snapshot)

	switch key {
	case "up", "k":
		m.tagCursor--
	case "down", "j":
		m.tagCursor++
	case "pgup":
		m.tagCursor -= m.tableHeight()
	case "pgdown":
		m.tagCursor += m.tableHeight()
	case "home":
		m.tagCursor = 0
	case "end":
		m.tagCursor = len(rows) - 1
	case "enter":
		if len(rows) == 0 {
			return m, nil
		}

		row := rows[m.tagCursor]
		m.panel, m.details = DetailsPanel, details{row: row}

		if row.HasRelease {
			return m, m.effects.Details(row.Tag)
		}

		return m, nil
	default:
		kind, ok := board.KindOfKey(key)

		if !ok {
			return m, nil
		}

		row := board.Row{}

		if len(rows) > 0 {
			row = rows[m.tagCursor]
		}

		action, why := board.Check(m.snapshot, row, kind)

		if why != "" {
			m.status = key + ": " + why

			return m, nil
		}

		return m.start(kind.Label()+" "+action.Tag, m.effects.Plan(action))
	}

	m.clampCursor()
	m.status = ""

	return m, nil
}

func (m Model) appcastKey(key string) (tea.Model, tea.Cmd) {
	slot := m.slotName()

	switch key {
	case "up", "k":
		m.slotCursor = 0
	case "down", "j":
		m.slotCursor = 1
	case "enter":
		m.panel = PickerPanel
		m.picker = picker{slot: slot, options: board.Options(m.snapshot, m.pending, slot)}
		current := m.pending.Of(slot)

		for index, option := range m.picker.options {
			if current.Set && option.Tag == current.Tag {
				m.picker.cursor = index
			}
		}
	case "x":
		m.pending, m.said = board.Choose(m.snapshot, m.pending, slot, "")
		m.status = slot + " is set to none (pending)"
	case "z":
		m.pending = m.pending.With(slot, board.Choice{})
		m.said = nil
		m.status = slot + "'s change is taken back"
	case "a":
		if m.snapshot.URLErr != "" {
			m.status = "a: " + m.snapshot.URLErr

			return m, nil
		}

		stable, beta := board.Effective(m.snapshot, m.pending)

		return m.start("Apply", m.effects.Prepare(stable, beta))
	}

	return m, nil
}

func (m Model) slotName() string {
	if m.slotCursor == 1 {
		return board.Beta
	}

	return board.Stable
}

func (m Model) pickerKey(key string) (tea.Model, tea.Cmd) {
	switch key {
	case "up", "k":
		if m.picker.cursor > 0 {
			m.picker.cursor--
		}
	case "down", "j":
		if m.picker.cursor < len(m.picker.options)-1 {
			m.picker.cursor++
		}
	case "esc", "q":
		m.panel = NoPanel
	case "enter":
		option := m.picker.options[m.picker.cursor]

		if option.Refusal != "" {
			m.status = option.Tag + ": " + option.Refusal

			return m, nil
		}

		m.pending, m.said = board.Choose(m.snapshot, m.pending, m.picker.slot, option.Tag)
		m.panel, m.status = NoPanel, ""
	}

	return m, nil
}

func (m Model) confirmKey(key string) (tea.Model, tea.Cmd) {
	switch key {
	case "y":
		if m.snapshot.DryRun {
			m.status = "Dry run: nothing is run."

			return m, nil
		}

		token := m.token
		m.token = nil

		return m.start(m.plan.Title, m.effects.Do(token))
	case "esc", "n", "q":
		token := m.token
		m.panel, m.token, m.status = NoPanel, nil, "Nothing was done."

		return m, m.effects.Discard(token)
	}

	return m, nil
}

func (m Model) reviewKey(key string) (tea.Model, tea.Cmd) {
	switch key {
	case "y":
		if m.snapshot.DryRun {
			m.status = "Dry run: nothing is published."

			return m, nil
		}

		if m.review.Case == ops.Nothing {
			return m, nil
		}

		review := m.review
		m.review = ops.Review{}

		return m.start(review.Plan.Title, m.effects.Publish(review))
	case "esc", "n", "q":
		review := m.review
		m.panel, m.review, m.status = NoPanel, ops.Review{}, "Nothing was published."

		if review.Case == ops.Nothing {
			m.status = ""
		}

		return m, m.effects.Discard(review)
	case "up", "k":
		m.diff.ScrollUp(1)
	case "down", "j":
		m.diff.ScrollDown(1)
	case "pgup":
		m.diff.PageUp()
	case "pgdown", "space":
		m.diff.PageDown()
	}

	return m, nil
}

func (m *Model) clampCursor() {
	rows := len(board.Rows(m.snapshot))

	if m.tagCursor >= rows {
		m.tagCursor = rows - 1
	}

	if m.tagCursor < 0 {
		m.tagCursor = 0
	}

	height := m.tableHeight()

	if m.tagCursor < m.tagTop {
		m.tagTop = m.tagCursor
	}

	if height > 0 && m.tagCursor >= m.tagTop+height {
		m.tagTop = m.tagCursor - height + 1
	}
}
