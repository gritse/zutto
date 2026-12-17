// Package project reads what the tool needs of Zutto.xcodeproj/project.xcproj.
package project

import (
	"fmt"
	"regexp"

	"github.com/gritse/zutto/Tools/release/internal/version"
)

// Path is where the project file is, from the top of the repository.
const Path = "Zutto.xcodeproj/project.xcproj"

var marketingVersion = regexp.MustCompile(`"MARKETING_VERSION(\[[^\]"]*\])?"\s*:\s*"([^"]*)"`)

// MarketingVersion is the one MARKETING_VERSION of the project's text. None, two
// different values, or one that is not a version is an error that says so.
func MarketingVersion(text string) (string, error) {
	matches := marketingVersion.FindAllStringSubmatch(text, -1)

	if len(matches) == 0 {
		return "", fmt.Errorf("%s has no MARKETING_VERSION", Path)
	}

	value := matches[0][2]

	for _, match := range matches[1:] {
		if match[2] != value {
			return "", fmt.Errorf("%s has two MARKETING_VERSIONs, %s and %s", Path, value, match[2])
		}
	}

	if !version.Valid(value) {
		return "", fmt.Errorf("the MARKETING_VERSION of %s, %q, is not a version of numbers and dots", Path, value)
	}

	return value, nil
}
