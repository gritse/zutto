// Package version is a marketing version as numbers: 0.1.10 comes after 0.1.9.
package version

import (
	"fmt"
	"strconv"
	"strings"
)

// Parse reads a version of numbers and dots.
func Parse(text string) ([]int, error) {
	if text == "" {
		return nil, fmt.Errorf("%q is not a version of numbers and dots", text)
	}

	parts := strings.Split(text, ".")
	numbers := make([]int, len(parts))

	for index, part := range parts {
		if part == "" || strings.Trim(part, "0123456789") != "" {
			return nil, fmt.Errorf("%q is not a version of numbers and dots", text)
		}

		number, err := strconv.Atoi(part)

		if err != nil {
			return nil, fmt.Errorf("%q is not a version of numbers and dots", text)
		}

		numbers[index] = number
	}

	return numbers, nil
}

// Valid says whether the text is a version.
func Valid(text string) bool {
	_, err := Parse(text)

	return err == nil
}

// Compare orders two versions as numbers, -1, 0 or 1; a missing part is lower than
// any (0.1 comes before 0.1.0, as tuples compare). Text that is not a version comes
// before any version, and two of them compare as strings.
func Compare(a, b string) int {
	first, errA := Parse(a)
	second, errB := Parse(b)

	switch {
	case errA != nil && errB != nil:
		return strings.Compare(a, b)
	case errA != nil:
		return -1
	case errB != nil:
		return 1
	}

	for index := 0; index < len(first) && index < len(second); index++ {
		if first[index] != second[index] {
			if first[index] < second[index] {
				return -1
			}

			return 1
		}
	}

	switch {
	case len(first) < len(second):
		return -1
	case len(first) > len(second):
		return 1
	}

	return 0
}

// Tag is the tag of a version: v and the version.
func Tag(version string) string {
	return "v" + version
}

// OfTag is the version a tag names, when it is v and a version.
func OfTag(tag string) (string, bool) {
	if !strings.HasPrefix(tag, "v") || !Valid(tag[1:]) {
		return "", false
	}

	return tag[1:], true
}

// Build reads a build number: a whole number from 1.
func Build(text string) (int, error) {
	if text == "" || strings.Trim(text, "0123456789") != "" || text[0] == '0' {
		return 0, fmt.Errorf("%q is not a build number, a whole number from 1", text)
	}

	number, err := strconv.Atoi(text)

	if err != nil || number < 1 {
		return 0, fmt.Errorf("%q is not a build number, a whole number from 1", text)
	}

	return number, nil
}
