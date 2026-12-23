// Package github is gh: the argument lists the tool runs and the JSON it reads.
package github

import (
	"encoding/json"
	"fmt"
	"strings"
	"time"

	"github.com/gritse/zutto/Tools/release/internal/run"
)

// ListLimit is how many releases are asked for. The screen says when it gets as many.
const ListLimit = 100

// Release is a release as the list gives it.
type Release struct {
	TagName      string    `json:"tagName"`
	Name         string    `json:"name"`
	IsDraft      bool      `json:"isDraft"`
	IsPrerelease bool      `json:"isPrerelease"`
	IsLatest     bool      `json:"isLatest"`
	PublishedAt  time.Time `json:"publishedAt"`
}

// Kind is the release as the screens say it.
func (r Release) Kind() string {
	switch {
	case r.IsDraft:
		return "draft"
	case r.IsPrerelease:
		return "prerelease"
	case r.IsLatest:
		return "release · latest"
	}

	return "release"
}

// Asset is a file of a release.
type Asset struct {
	Name string `json:"name"`
	Size int64  `json:"size"`
	URL  string `json:"url"`
}

// View is one release, read anew.
type View struct {
	TagName      string  `json:"tagName"`
	IsDraft      bool    `json:"isDraft"`
	IsPrerelease bool    `json:"isPrerelease"`
	Body         string  `json:"body"`
	Assets       []Asset `json:"assets"`
}

// Asset is the release's file of a name.
func (v View) Asset(name string) (Asset, bool) {
	for _, asset := range v.Assets {
		if asset.Name == name {
			return asset, true
		}
	}

	return Asset{}, false
}

// Run is a run of the release workflow.
type Run struct {
	DatabaseID int64     `json:"databaseId"`
	HeadBranch string    `json:"headBranch"`
	HeadSha    string    `json:"headSha"`
	Status     string    `json:"status"`
	Conclusion string    `json:"conclusion"`
	CreatedAt  time.Time `json:"createdAt"`
	URL        string    `json:"url"`
	Event      string    `json:"event"`
}

// UnderWay says whether the run has not ended.
func (r Run) UnderWay() bool {
	return r.Status != "completed"
}

// State is the run as the tags table says it.
func (r Run) State(now time.Time) string {
	switch r.Status {
	case "queued", "requested", "waiting", "pending":
		return "queued"
	case "in_progress":
		minutes := int(now.Sub(r.CreatedAt).Minutes())

		if minutes < 0 {
			minutes = 0
		}

		return fmt.Sprintf("building %dm", minutes)
	case "completed":
		switch r.Conclusion {
		case "success":
			return "done"
		case "cancelled":
			return "cancelled"
		case "failure", "timed_out", "startup_failure":
			return "failed"
		}

		return r.Conclusion
	}

	return r.Status
}

// RunOf is a tag's run: the newest run started on the tag for the commit the tag
// names on github. A run of an older commit under the same tag name is not its run.
func RunOf(runs []Run, tag, commit string) (Run, bool) {
	var found Run
	ok := false

	for _, r := range runs {
		if r.HeadBranch != tag || r.HeadSha != commit || commit == "" {
			continue
		}

		if !ok || r.CreatedAt.After(found.CreatedAt) {
			found, ok = r, true
		}
	}

	return found, ok
}

// UnderWayOn is a run started on a tag's name that has not ended, whatever commit
// it was started for: such a run publishes the tag's release when it is done.
func UnderWayOn(runs []Run, tag string) (Run, bool) {
	for _, r := range runs {
		if r.HeadBranch == tag && r.UnderWay() {
			return r, true
		}
	}

	return Run{}, false
}

func gh(arguments ...string) run.Command {
	return run.Command{Argv: append([]string{"gh"}, arguments...)}
}

// ListReleases lists the releases.
func ListReleases(repository string) run.Command {
	return gh("release", "list", "-R", repository, "--limit", fmt.Sprint(ListLimit), "--json", "tagName,name,isDraft,isPrerelease,isLatest,publishedAt")
}

// ListRuns lists the release workflow's runs.
func ListRuns(repository, workflow string) run.Command {
	return gh("run", "list", "-R", repository, "--workflow", workflow, "--limit", "50", "--json", "databaseId,headBranch,headSha,status,conclusion,createdAt,url,event")
}

// ViewRelease reads one release.
func ViewRelease(repository, tag string) run.Command {
	return gh("release", "view", tag, "-R", repository, "--json", "tagName,isDraft,isPrerelease,body,assets")
}

// Body reads a release's body alone.
func Body(repository, tag string) run.Command {
	return gh("release", "view", tag, "-R", repository, "--json", "body")
}

// Download downloads a release's file into a folder.
func Download(repository, tag, name, folder string) run.Command {
	return gh("release", "download", tag, "-R", repository, "-p", name, "-D", folder)
}

// VerifyAttestation checks that a file was built by the workflow from the tag.
func VerifyAttestation(file, repository, signerWorkflow, tag string) run.Command {
	return gh("attestation", "verify", file, "--repo", repository, "--signer-workflow", signerWorkflow, "--source-ref", "refs/tags/"+tag)
}

func writes(command run.Command) run.Command {
	command.Writes = true

	return command
}

// RunWorkflow starts the workflow on a tag.
func RunWorkflow(repository, workflow, tag string) run.Command {
	return writes(gh("workflow", "run", workflow, "-R", repository, "--ref", tag))
}

// Promote makes a prerelease a full release and the latest.
func Promote(repository, tag string) run.Command {
	return writes(gh("release", "edit", tag, "-R", repository, "--prerelease=false", "--latest"))
}

// MakeLatest makes a full release the latest.
func MakeLatest(repository, tag string) run.Command {
	return writes(gh("release", "edit", tag, "-R", repository, "--latest"))
}

// EditNotes gives a release a body from a file.
func EditNotes(repository, tag, file string) run.Command {
	return writes(gh("release", "edit", tag, "-R", repository, "--notes-file", file))
}

// ParseReleases reads ListReleases's output.
func ParseReleases(out string) ([]Release, error) {
	var releases []Release

	if err := json.Unmarshal([]byte(out), &releases); err != nil {
		return nil, fmt.Errorf("gh's list of releases cannot be read: %v", err)
	}

	return releases, nil
}

// ParseRuns reads ListRuns's output.
func ParseRuns(out string) ([]Run, error) {
	var runs []Run

	if err := json.Unmarshal([]byte(out), &runs); err != nil {
		return nil, fmt.Errorf("gh's list of runs cannot be read: %v", err)
	}

	return runs, nil
}

// ParseView reads ViewRelease's or Body's output.
func ParseView(out string) (View, error) {
	var view View

	if err := json.Unmarshal([]byte(out), &view); err != nil {
		return View{}, fmt.Errorf("gh's release cannot be read: %v", err)
	}

	return view, nil
}

// BuiltFrom begins the text release.yml writes into every release's body.
const BuiltFrom = "Built from "

// NotesOf is the maintainer's notes in a release's body: the part above the first
// line that begins with "Built from", trimmed. A body without that line is all notes.
func NotesOf(body string) string {
	body = strings.ReplaceAll(body, "\r\n", "\n")
	lines := strings.SplitAfter(body, "\n")

	for index, line := range lines {
		if strings.HasPrefix(line, BuiltFrom) {
			return strings.TrimSpace(strings.Join(lines[:index], ""))
		}
	}

	return strings.TrimSpace(body)
}

// MergeNotes is a release's new body: the notes above the build's text, which
// begins with "Built from", with a blank line between, so that notes given again
// replace the ones before. A body without that text is kept whole below the notes.
// No notes leave the build's text alone.
func MergeNotes(notes, body string) string {
	body = strings.ReplaceAll(body, "\r\n", "\n")
	lines := strings.SplitAfter(body, "\n")
	below := body

	for index, line := range lines {
		if strings.HasPrefix(line, BuiltFrom) {
			below = strings.Join(lines[index:], "")

			break
		}
	}

	notes = strings.TrimRight(notes, " \t\r\n")
	below = strings.TrimLeft(below, "\n")

	if notes == "" {
		return below
	}

	return notes + "\n\n" + below
}
