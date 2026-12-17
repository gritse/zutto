package board

import (
	"strconv"
	"strings"

	"github.com/gritse/zutto/Tools/release/internal/appcast"
	"github.com/gritse/zutto/Tools/release/internal/ops"
	"github.com/gritse/zutto/Tools/release/internal/repo"
	"github.com/gritse/zutto/Tools/release/internal/version"
)

// Slot names.
const (
	Stable = "stable"
	Beta   = "beta"
)

// PublishedSlots is the tags of the published feed's slots; "" is none.
func PublishedSlots(s ops.Snapshot) (stable, beta string) {
	st, b, _ := s.Pages.Feed.Slots()

	if st != nil {
		stable = version.Tag(st.Version)
	}

	if b != nil {
		beta = version.Tag(b.Version)
	}

	return stable, beta
}

// PublishedEntry is a slot's published entry.
func PublishedEntry(s ops.Snapshot, slot string) *appcast.Entry {
	st, b, _ := s.Pages.Feed.Slots()

	if slot == Stable {
		return st
	}

	return b
}

// Choice is a slot's pending change.
type Choice struct {
	Set bool   // false: the slot stays as it is published
	Tag string // "" is none
}

// Pending is what the maintainer chose and has not applied.
type Pending struct {
	Stable, Beta Choice
}

// Of is a slot's pending choice.
func (p Pending) Of(slot string) Choice {
	if slot == Stable {
		return p.Stable
	}

	return p.Beta
}

// With is the pending change with a slot set.
func (p Pending) With(slot string, choice Choice) Pending {
	if slot == Stable {
		p.Stable = choice
	} else {
		p.Beta = choice
	}

	return p
}

// Any says whether anything is pending.
func (p Pending) Any() bool {
	return p.Stable.Set || p.Beta.Set
}

// Effective is the slots as Apply would make them.
func Effective(s ops.Snapshot, p Pending) (stable, beta string) {
	stable, beta = PublishedSlots(s)

	if p.Stable.Set {
		stable = p.Stable.Tag
	}

	if p.Beta.Set {
		beta = p.Beta.Tag
	}

	return stable, beta
}

// Option is a release in a slot's picker.
type Option struct {
	Tag     string // "" is none
	Kind    string
	Refusal string // why it cannot be taken; "" when it can
}

// Options is a slot's picker: none first, then the releases.
func Options(s ops.Snapshot, p Pending, slot string) []Option {
	options := []Option{{Tag: "", Kind: "no entry"}}
	stable, _ := Effective(s, p)
	stableVersion, _ := version.OfTag(stable)

	for _, release := range s.Releases {
		option := Option{Tag: release.TagName, Kind: release.Kind()}
		v, ok := version.OfTag(release.TagName)

		switch {
		case !ok:
			option.Refusal = "not a tag of a version"
		case release.IsDraft:
			option.Refusal = "a draft"
		case slot == Stable && release.IsPrerelease:
			option.Refusal = "a prerelease: promote it in Tags first"
		case slot == Beta && stableVersion != "" && version.Compare(v, stableVersion) <= 0:
			option.Refusal = "not newer than stable (" + stableVersion + ")"
		}

		options = append(options, option)
	}

	return options
}

// Choose sets a slot, and says what else that does: a beta that stable reaches is
// taken out, and stable going back is warned of.
func Choose(s ops.Snapshot, p Pending, slot, tag string) (Pending, []string) {
	var said []string
	p = p.With(slot, Choice{Set: true, Tag: tag})

	if slot == Stable && tag != "" {
		v, _ := version.OfTag(tag)
		_, beta := Effective(s, p)

		if betaVersion, ok := version.OfTag(beta); ok && version.Compare(betaVersion, v) <= 0 {
			p = p.With(Beta, Choice{Set: true, Tag: ""})
			said = append(said, "beta "+beta+" is taken out: stable reaches it")
		}

		if published := PublishedEntry(s, Stable); published != nil && version.Compare(v, published.Version) < 0 {
			said = append(said, "stable goes back from "+published.Version+" to "+v+": apps that have "+published.Version+" keep it")
		}
	}

	return p, said
}

// PendingLines is the pending changes in words.
func PendingLines(s ops.Snapshot, p Pending) []string {
	var lines []string
	stable, beta := PublishedSlots(s)

	for _, slot := range []struct {
		name, published string
		choice          Choice
	}{{Stable, stable, p.Stable}, {Beta, beta, p.Beta}} {
		if slot.choice.Set && slot.choice.Tag != slot.published {
			lines = append(lines, slot.name+" "+orNone(slot.published)+" -> "+orNone(slot.choice.Tag))
		}
	}

	return lines
}

func orNone(tag string) string {
	if tag == "" {
		return "none"
	}

	return tag
}

// Flags is what the appcast tab says beside the slots, never blocking.
func Flags(s ops.Snapshot, p Pending) []string {
	var flags []string
	stable, _ := PublishedSlots(s)

	if latest, ok := s.Latest(); ok && s.Pages.Err == "" {
		switch {
		case stable == "":
			flags = append(flags, "GitHub's latest is "+latest.TagName+", and the stable slot is none.")
		case latest.TagName != stable:
			flags = append(flags, "GitHub's latest is "+latest.TagName+", the stable slot is "+stable+".")
		default:
			flags = append(flags, "GitHub's latest release is "+latest.TagName+", as the stable slot.")
		}
	}

	switch s.Pages.Relation {
	case repo.OriginBehind:
		flags = append(flags, "origin's gh-pages is behind github's: Apply brings it up.")
	case repo.GitHubBehind:
		flags = append(flags, "github's gh-pages is behind origin's: it is not published yet; Apply pushes it.")
	case repo.OnlyOrigin:
		flags = append(flags, "only origin has gh-pages: nothing is published yet; Apply pushes it.")
	case repo.OnlyGitHub:
		flags = append(flags, "only github has gh-pages: Apply brings origin up.")
	case repo.Diverged:
		flags = append(flags, "origin's and github's gh-pages diverged ("+repo.Short(s.Pages.Origin)+", "+repo.Short(s.Pages.GitHub)+"): Apply is refused until one is set to the other by hand.")
	}

	for _, entry := range s.Pages.Feed.Entries {
		if entry.URL != s.Settings.ArchiveURL(entry.Version) {
			flags = append(flags, entry.Version+"'s archive is "+entry.URL+", not this repository's release.")
		}
	}

	_, _, rest := s.Pages.Feed.Slots()

	for _, entry := range rest {
		flags = append(flags, entry.Version+" is in the feed but in no slot: the next Apply takes it out.")
	}

	return flags
}

// SlotCells is a slot as the appcast tab shows it, a cell for each of its columns.
func SlotCells(s ops.Snapshot, slot string) []string {
	entry := PublishedEntry(s, slot)

	if entry == nil {
		return []string{"none"}
	}

	tag := version.Tag(entry.Version)
	parts := []string{tag, "build " + itoa(entry.Build)}

	if release, ok := s.Release(tag); ok {
		parts = append(parts, release.Kind())
	} else {
		parts = append(parts, "no release")
	}

	if date := shortDate(entry.Date); date != "" {
		parts = append(parts, "since "+date)
	}

	return parts
}

func shortDate(pubDate string) string {
	fields := strings.Fields(pubDate)

	if len(fields) >= 4 {
		return strings.Join(fields[1:4], " ")
	}

	return pubDate
}

func itoa(n int) string {
	return strconv.Itoa(n)
}
