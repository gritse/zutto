package tui

import (
	"strings"

	"charm.land/lipgloss/v2"
)

// truncate cuts a line, styles and all, to a width.
func truncate(line string, width int) string {
	return lipgloss.NewStyle().MaxWidth(width).Render(strings.TrimRight(line, "\n"))
}
