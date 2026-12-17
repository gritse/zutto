// Package tui is the screens: a Bubble Tea model of plain data, whose Update decides
// nothing about releases (it asks board) and starts work only through Effects, and
// whose View draws from the model alone.
package tui

import (
	"charm.land/bubbles/v2/spinner"
	"charm.land/bubbles/v2/viewport"
	tea "charm.land/bubbletea/v2"

	"github.com/gritse/zutto/Tools/release/internal/board"
	"github.com/gritse/zutto/Tools/release/internal/github"
	"github.com/gritse/zutto/Tools/release/internal/ops"
)

// Panel is what is open over the tab.
type Panel int

const (
	NoPanel Panel = iota
	ConfirmPanel
	ProgressPanel
	PickerPanel
	ReviewPanel
	ReportPanel
	HelpPanel
	DetailsPanel
)

// Tab is one of the two tabs.
type Tab int

const (
	TagsTab Tab = iota
	AppcastTab
)

// Model is the screen's state.
type Model struct {
	effects Effects

	snapshot ops.Snapshot
	loaded   bool
	busy     bool   // an effect runs
	working  string // what runs, for the progress panel's title

	tab        Tab
	tagCursor  int
	tagTop     int
	slotCursor int // 0 stable, 1 beta
	pending    board.Pending
	said       []string // what the last choice of a slot did beside it
	warnings   []string // the last review's warnings, shown in the appcast tab

	panel   Panel
	plan    ops.Plan
	token   any
	review  ops.Review
	report  ops.Report
	failure string // an action that stopped before its plan
	steps   []ops.Step
	picker  picker
	details details

	status string

	width, height int
	spinner       spinner.Model
	diff          viewport.Model
}

type picker struct {
	slot    string
	options []board.Option
	cursor  int
}

type details struct {
	row     board.Row
	view    github.View
	loaded  bool
	failure string
}

// New is the model on its effects.
func New(effects Effects) Model {
	return Model{
		effects: effects,
		width:   100,
		height:  30,
		spinner: spinner.New(spinner.WithSpinner(spinner.Line)),
		diff:    viewport.New(),
	}
}

// Init loads the snapshot.
func (m Model) Init() tea.Cmd {
	return tea.Batch(m.effects.Load(), m.spinner.Tick)
}
