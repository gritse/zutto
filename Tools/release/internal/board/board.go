// Package board is what the screens show, derived from a snapshot: the rows of the
// tags tab, which actions a row takes and why one is refused, the appcast's slots,
// what is pending and the flags. It runs nothing.
package board

import (
	"fmt"
	"sort"
	"strings"

	"github.com/gritse/zutto/Tools/release/internal/github"
	"github.com/gritse/zutto/Tools/release/internal/ops"
	"github.com/gritse/zutto/Tools/release/internal/repo"
	"github.com/gritse/zutto/Tools/release/internal/version"
)

// Kind is an action of the tags tab.
type Kind int

const (
	NewTag Kind = iota
	PushTag
	RunWorkflow
	Promote
	MakeLatest
	EditNotes
	DeleteTag
)

// Key is the key of an action.
func (k Kind) Key() string {
	return [...]string{"n", "u", "w", "p", "l", "e", "d"}[k]
}

// Label is the action as the help line says it.
func (k Kind) Label() string {
	return [...]string{"new tag", "push tag", "run workflow", "promote", "make latest", "edit notes", "delete tag"}[k]
}

// Kinds is every action, in the order of the help line.
var Kinds = []Kind{NewTag, PushTag, RunWorkflow, Promote, MakeLatest, EditNotes, DeleteTag}

// KindOfKey is the action of a key.
func KindOfKey(key string) (Kind, bool) {
	for _, kind := range Kinds {
		if kind.Key() == key {
			return kind, true
		}
	}

	return 0, false
}

// Action is an action on a tag.
type Action struct {
	Kind Kind
	Tag  string
}

// Row is one row of the tags tab. On says "?" for a place that could not be read.
type Row struct {
	Tag       string
	Proposal  bool // the tag the version at the branch's head would get
	Versioned bool // v and a version: only these take actions
	Commit    string
	On        string // "L O G", "·" where it is not, "!" where its object differs
	Release   string // its release's kind, "not tagged yet", or ""
	Run       string
	Appcast   string // "stable", "beta", or ""

	Local, Origin, GitHub bool
	Differs               bool
	HasRelease            bool
	ReleaseOf             github.Release
	RunOf                 github.Run
	HasRun                bool
}

// Rows is the tags tab: the proposal first, then the versions newest first, then
// the other tags by name.
func Rows(s ops.Snapshot) []Row {
	names := map[string]bool{}

	for _, tag := range s.Local {
		names[tag.Name] = true
	}

	for _, name := range s.Origin.Refs.TagNames() {
		names[name] = true
	}

	for _, name := range s.GitHub.Refs.TagNames() {
		names[name] = true
	}

	for _, release := range s.Releases {
		names[release.TagName] = true
	}

	var rows []Row

	if tag, ok := Proposal(s); ok {
		rows = append(rows, Row{Tag: tag, Proposal: true, Versioned: true, Commit: repo.Short8(s.Head), On: "· · ·", Release: "not tagged yet"})
	}

	var tags []string

	for name := range names {
		tags = append(tags, name)
	}

	sort.Slice(tags, func(i, j int) bool {
		a, okA := version.OfTag(tags[i])
		b, okB := version.OfTag(tags[j])

		switch {
		case okA && okB:
			return version.Compare(a, b) > 0
		case okA != okB:
			return okA
		}

		return tags[i] < tags[j]
	})

	stable, beta := PublishedSlots(s)

	for _, name := range tags {
		rows = append(rows, row(s, name, stable, beta))
	}

	return rows
}

func row(s ops.Snapshot, name, stable, beta string) Row {
	r := Row{Tag: name}
	_, r.Versioned = version.OfTag(name)

	local, hasLocal := s.LocalTag(name)
	origin, hasOrigin := s.Origin.Has(name)
	gitHub, hasGitHub := s.GitHub.Has(name)
	r.Local, r.Origin, r.GitHub = hasLocal, hasOrigin, hasGitHub

	objects := []struct {
		letter string
		known  bool
		has    bool
		object string
		commit string
	}{{"L", s.LocalErr == "", hasLocal, local.Object, local.Commit}, {"O", s.Origin.Reached, hasOrigin, origin.Object, origin.Commit}, {"G", s.GitHub.Reached, hasGitHub, gitHub.Object, gitHub.Commit}}

	count := map[string]int{}

	for _, o := range objects {
		if o.has {
			count[o.object]++
		}
	}

	r.Differs = len(count) > 1
	var letters []string

	for _, o := range objects {
		switch {
		case !o.known:
			letters = append(letters, "?")
		case !o.has:
			letters = append(letters, "·")
		case r.Differs && count[o.object] < 2:
			letters = append(letters, "!")
		default:
			letters = append(letters, o.letter)
		}

		if r.Commit == "" && o.has {
			r.Commit = repo.Short8(o.commit)
		}
	}

	if hasGitHub {
		r.Commit = repo.Short8(gitHub.Commit)
	}

	r.On = strings.Join(letters, " ")

	if release, ok := s.Release(name); ok {
		r.HasRelease, r.ReleaseOf, r.Release = true, release, release.Kind()
	}

	if hasGitHub {
		if run, ok := github.RunOf(s.Runs, name, gitHub.Commit); ok {
			r.HasRun, r.RunOf, r.Run = true, run, run.State(s.Read)
		}
	}

	switch name {
	case stable:
		r.Appcast = "stable"
	case beta:
		r.Appcast = "beta"
	}

	return r
}

// Proposal is the tag of the version at the branch's head, when no such tag is
// anywhere.
func Proposal(s ops.Snapshot) (string, bool) {
	if s.Version == "" {
		return "", false
	}

	tag := version.Tag(s.Version)

	if _, ok := s.LocalTag(tag); ok {
		return "", false
	}

	if _, ok := s.Origin.Has(tag); ok {
		return "", false
	}

	if _, ok := s.GitHub.Has(tag); ok {
		return "", false
	}

	if _, ok := s.Release(tag); ok {
		return "", false
	}

	return tag, true
}

// MainsDiffer says where the branch is when the checkout and the remotes do not
// agree, or "".
func MainsDiffer(s ops.Snapshot) string {
	branch := s.Branch
	o, g := s.Origin.Refs.Heads[branch], s.GitHub.Refs.Heads[branch]

	if s.Head != "" && o == s.Head && g == s.Head {
		return ""
	}

	short := func(sha string) string {
		if sha == "" {
			return "nowhere"
		}

		return repo.Short(sha)
	}

	return fmt.Sprintf("%s is %s here, %s on origin, %s on github", branch, short(s.Head), short(o), short(g))
}

// Check says whether a row takes an action, and why not when it does not.
func Check(s ops.Snapshot, r Row, kind Kind) (Action, string) {
	action := Action{Kind: kind, Tag: r.Tag}

	if kind == NewTag {
		switch {
		case r.Proposal && s.URLErr != "":
			return action, s.URLErr
		case r.Proposal && MainsDiffer(s) != "":
			return action, MainsDiffer(s) + ": a tag is made only when the three are one commit"
		case r.Proposal:
			return action, ""
		case s.VersionErr != "":
			return action, s.VersionErr
		case s.Version != "":
			if _, ok := Proposal(s); ok {
				return action, "a new tag is made on the first row, " + version.Tag(s.Version)
			}

			return action, version.Tag(s.Version) + " is tagged already: raise MARKETING_VERSION for a new tag"
		}

		return action, "the version is not known"
	}

	switch {
	case r.Proposal:
		return action, r.Tag + " is not tagged yet: n makes it"
	case !r.Versioned:
		return action, r.Tag + " is not a tag of a version"
	case s.URLErr != "":
		return action, s.URLErr
	}

	switch kind {
	case PushTag:
		switch {
		case !r.Local:
			return action, r.Tag + " is not in the checkout: fetch it first"
		case r.Differs:
			return action, "the places that have " + r.Tag + " do not have the same object: the tool never moves a tag"
		case r.Origin && r.GitHub:
			return action, "both remotes have " + r.Tag
		}
	case RunWorkflow:
		switch {
		case !r.GitHub:
			return action, r.Tag + " is not on github: push it first (u)"
		case r.Differs:
			return action, "the places that have " + r.Tag + " do not have the same object"
		case r.HasRelease:
			return action, r.Tag + " has a release already"
		case r.HasRun && r.RunOf.UnderWay():
			return action, r.Tag + " has a run under way (" + r.Run + ")"
		}
	case Promote:
		switch {
		case !r.HasRelease:
			return action, r.Tag + " has no release: start the workflow on it (w)"
		case r.ReleaseOf.IsDraft:
			return action, r.Tag + " is a draft"
		case !r.ReleaseOf.IsPrerelease:
			return action, r.Tag + " is a full release already"
		}
	case MakeLatest:
		switch {
		case !r.HasRelease:
			return action, r.Tag + " has no release"
		case r.ReleaseOf.IsDraft:
			return action, r.Tag + " is a draft"
		case r.ReleaseOf.IsPrerelease:
			return action, r.Tag + " is a prerelease: promote it (p)"
		case r.ReleaseOf.IsLatest:
			return action, r.Tag + " is the latest already"
		}
	case EditNotes:
		if !r.HasRelease {
			return action, r.Tag + " has no release"
		}
	case DeleteTag:
		if r.HasRelease {
			return action, r.Tag + " has a release: only a tag without one is deleted"
		}

		if s.ReleasesErr != "" {
			return action, "whether " + r.Tag + " has a release is not known: " + s.ReleasesErr
		}

		if run, ok := github.UnderWayOn(s.Runs, r.Tag); ok {
			return action, r.Tag + " has a run under way (" + run.State(s.Read) + "), which would publish its release"
		}
	}

	return action, ""
}
