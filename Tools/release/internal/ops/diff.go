package ops

import (
	"fmt"
	"strings"
)

// UnifiedDiff is a unified diff of two texts, line by line, with three lines of
// context; "" when they are the same. The feeds are a few dozen lines, so the
// longest common subsequence is found directly.
func UnifiedDiff(fromName, toName, from, to string) string {
	if from == to {
		return ""
	}

	a, b := lines(from), lines(to)
	n, m := len(a), len(b)
	common := make([][]int, n+1)

	for i := range common {
		common[i] = make([]int, m+1)
	}

	for i := n - 1; i >= 0; i-- {
		for j := m - 1; j >= 0; j-- {
			if a[i] == b[j] {
				common[i][j] = common[i+1][j+1] + 1
			} else {
				common[i][j] = max(common[i+1][j], common[i][j+1])
			}
		}
	}

	type edit struct {
		kind byte // ' ', '-', '+'
		text string
		i, j int // line numbers before it, in a and b
	}

	var edits []edit
	i, j := 0, 0

	for i < n || j < m {
		switch {
		case i < n && j < m && a[i] == b[j]:
			edits = append(edits, edit{' ', a[i], i, j})
			i, j = i+1, j+1
		case j < m && (i == n || common[i][j+1] >= common[i+1][j]):
			edits = append(edits, edit{'+', b[j], i, j})
			j++
		default:
			edits = append(edits, edit{'-', a[i], i, j})
			i++
		}
	}

	const context = 3
	var out strings.Builder

	out.WriteString("--- " + fromName + "\n+++ " + toName + "\n")

	for start := 0; start < len(edits); {
		for start < len(edits) && edits[start].kind == ' ' {
			start++
		}

		if start == len(edits) {
			break
		}

		first := max(start-context, 0)
		end := start

		for end < len(edits) {
			if edits[end].kind != ' ' {
				end++

				continue
			}

			run := end

			for run < len(edits) && edits[run].kind == ' ' {
				run++
			}

			if run == len(edits) || run-end > 2*context {
				end = min(end+context, len(edits))

				break
			}

			end = run
		}

		fromCount, toCount := 0, 0

		for _, e := range edits[first:end] {
			if e.kind != '+' {
				fromCount++
			}

			if e.kind != '-' {
				toCount++
			}
		}

		fromStart, toStart := edits[first].i+1, edits[first].j+1

		if fromCount == 0 {
			fromStart--
		}

		if toCount == 0 {
			toStart--
		}

		fmt.Fprintf(&out, "@@ -%d,%d +%d,%d @@\n", fromStart, fromCount, toStart, toCount)

		for _, e := range edits[first:end] {
			out.WriteString(string(e.kind) + e.text + "\n")
		}

		start = end
	}

	return out.String()
}

func lines(text string) []string {
	if text == "" {
		return nil
	}

	split := strings.SplitAfter(text, "\n")

	if split[len(split)-1] == "" {
		split = split[:len(split)-1]
	}

	for index, line := range split {
		if strings.HasSuffix(line, "\n") {
			split[index] = strings.TrimSuffix(line, "\n")
		} else {
			split[index] = line + "\n\\ No newline at end of file"
		}
	}

	return split
}
