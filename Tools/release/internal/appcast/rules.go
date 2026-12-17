package appcast

import (
	"fmt"
	"strings"
	"unicode/utf8"

	"github.com/gritse/zutto/Tools/release/internal/version"
)

// Refused is what the feed cannot take, in words for the maintainer.
type Refused struct{ Reason string }

func (r Refused) Error() string { return r.Reason }

func refuse(format string, arguments ...any) error {
	return Refused{Reason: fmt.Sprintf(format, arguments...)}
}

// CleanNotes is the notes as the feed carries them: UTF-8, CRLF and CR as LF,
// trimmed. Characters XML 1.0 cannot carry are refused, never replaced.
func CleanNotes(notes string) (string, error) {
	if !utf8.ValidString(notes) {
		return "", refuse("the notes are not UTF-8 text")
	}

	notes = strings.ReplaceAll(notes, "\r\n", "\n")
	notes = strings.ReplaceAll(notes, "\r", "\n")
	notes = strings.TrimSpace(notes)

	for _, character := range notes {
		if !xmlCharacter(character) {
			return "", refuse("the notes have a character XML cannot carry (U+%04X)", character)
		}
	}

	return notes, nil
}

func xmlCharacter(r rune) bool {
	return r == '\t' || r == '\n' || r == '\r' ||
		(r >= 0x20 && r <= 0xD7FF) || (r >= 0xE000 && r <= 0xFFFD) || (r >= 0x10000 && r <= 0x10FFFF)
}

func checkEntry(slot string, entry Entry) error {
	if _, err := version.Parse(entry.Version); err != nil {
		return refuse("the %s entry: %v", slot, err)
	}

	if entry.Build < 1 {
		return refuse("the %s entry, %s, has build number %d: a build number is a whole number from 1", slot, entry.Version, entry.Build)
	}

	if entry.MinimumSystem == "" || entry.URL == "" || entry.Signature == "" || entry.Length <= 0 {
		return refuse("the %s entry, %s, lacks its least macOS, its archive, its signature or its length", slot, entry.Label())
	}

	if entry.Date == "" {
		return refuse("the %s entry, %s, has no date", slot, entry.Label())
	}

	return nil
}

// CheckPair is the rule of the two slots: two different releases, and beta's version
// and build number both higher than stable's. Sparkle compares the build number, so
// a beta below stable would never be offered, and one at stable's would be the same.
func CheckPair(stable, beta *Entry) error {
	if stable == nil || beta == nil {
		return nil
	}

	if stable.Version == beta.Version || stable.Build == beta.Build {
		return refuse("beta, %s, has the version or the build number of stable, %s: every release has a version and a build number of its own", beta.Label(), stable.Label())
	}

	if version.Compare(beta.Version, stable.Version) <= 0 {
		return refuse("beta, %s, is not newer than stable, %s: a beta comes after the stable release", beta.Label(), stable.Label())
	}

	if beta.Build <= stable.Build {
		return refuse("beta, %s, is out of order with stable, %s: a higher version needs a higher build number", beta.Label(), stable.Label())
	}

	return nil
}
