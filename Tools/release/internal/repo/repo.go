// Package repo is git: the argument lists the tool runs and the parsers of what git
// prints. It runs nothing itself.
package repo

import (
	"path/filepath"
	"regexp"
	"sort"
	"strings"

	"github.com/gritse/zutto/Tools/release/internal/run"
)

// The two remotes, in the order every push goes.
const (
	Origin = "origin"
	GitHub = "github"
)

// Remotes is the order of the pushes: origin first, github, which is public, last.
var Remotes = []string{Origin, GitHub}

// Git is `git -C <dir> <arguments>`.
func Git(dir string, arguments ...string) run.Command {
	return run.Command{Argv: append([]string{"git", "-C", dir}, arguments...)}
}

// Head is the commit a branch of the checkout names.
func Head(dir, branch string) run.Command {
	return Git(dir, "rev-parse", "--verify", "--quiet", "refs/heads/"+branch+"^{commit}")
}

// Tags lists the checkout's tags: name, object, and the commit an annotated tag names.
func Tags(dir string) run.Command {
	return Git(dir, "for-each-ref", "--format=%(refname:strip=2)%09%(objectname)%09%(*objectname)", "refs/tags")
}

// LsRemote lists what a remote has.
func LsRemote(dir, remote string, refs ...string) run.Command {
	return Git(dir, append([]string{"ls-remote", remote}, refs...)...)
}

// Show prints a file of a commit.
func Show(dir, commit, path string) run.Command {
	return Git(dir, "show", commit+":"+path)
}

// URL is a remote's address, its fetch one or its push one.
func URL(dir, remote string, push bool) run.Command {
	if push {
		return Git(dir, "remote", "get-url", "--push", remote)
	}

	return Git(dir, "remote", "get-url", remote)
}

// MakeTag is the signed tag of a version on a commit. It is lent the terminal: git
// may ask for the signing key's passphrase.
func MakeTag(dir, tag, version, commit string) run.Command {
	command := Git(dir, "tag", "-s", "-m", "Zutto "+version, tag, commit)
	command.Terminal = true
	command.Writes = true

	return command
}

// PushTag pushes a tag of the checkout to a remote.
func PushTag(dir, remote, tag string) run.Command {
	command := Git(dir, "push", "--quiet", remote, "refs/tags/"+tag+":refs/tags/"+tag)
	command.Writes = true

	return command
}

// DeleteRemoteTag deletes a tag on a remote.
func DeleteRemoteTag(dir, remote, tag string) run.Command {
	command := Git(dir, "push", "--quiet", "--delete", remote, "refs/tags/"+tag)
	command.Writes = true

	return command
}

// DeleteTag deletes a tag of the checkout.
func DeleteTag(dir, tag string) run.Command {
	command := Git(dir, "tag", "-d", tag)
	command.Writes = true

	return command
}

// TagObject is the object a tag of the checkout names.
func TagObject(dir, tag string) run.Command {
	return Git(dir, "rev-parse", "--verify", "--quiet", "refs/tags/"+tag)
}

// LocalTag is a tag of the checkout.
type LocalTag struct {
	Name   string
	Object string // the tag object, or the commit of a lightweight tag
	Commit string // the commit it names
}

// ParseTags reads Tags's output.
func ParseTags(out string) []LocalTag {
	var tags []LocalTag

	for _, line := range strings.Split(out, "\n") {
		fields := strings.Split(line, "\t")

		if len(fields) < 2 || fields[0] == "" {
			continue
		}

		tag := LocalTag{Name: fields[0], Object: fields[1], Commit: fields[1]}

		if len(fields) > 2 && fields[2] != "" {
			tag.Commit = fields[2]
		}

		tags = append(tags, tag)
	}

	return tags
}

// TagRef is a tag on a remote.
type TagRef struct {
	Object string // the tag object, or the commit of a lightweight tag
	Commit string // the commit it names
}

// Refs is what a remote has.
type Refs struct {
	Heads map[string]string
	Tags  map[string]TagRef
}

// ParseLsRemote reads ls-remote's output, with annotated tags' peeled lines.
func ParseLsRemote(out string) Refs {
	refs := Refs{Heads: map[string]string{}, Tags: map[string]TagRef{}}
	peeled := map[string]string{}

	for _, line := range strings.Split(out, "\n") {
		fields := strings.Fields(line)

		if len(fields) != 2 {
			continue
		}

		sha, name := fields[0], fields[1]

		switch {
		case strings.HasPrefix(name, "refs/heads/"):
			refs.Heads[strings.TrimPrefix(name, "refs/heads/")] = sha
		case strings.HasPrefix(name, "refs/tags/") && strings.HasSuffix(name, "^{}"):
			peeled[strings.TrimSuffix(strings.TrimPrefix(name, "refs/tags/"), "^{}")] = sha
		case strings.HasPrefix(name, "refs/tags/"):
			refs.Tags[strings.TrimPrefix(name, "refs/tags/")] = TagRef{Object: sha, Commit: sha}
		}
	}

	for name, commit := range peeled {
		if tag, ok := refs.Tags[name]; ok {
			tag.Commit = commit
			refs.Tags[name] = tag
		}
	}

	return refs
}

// TagNames is the names of the tags, sorted.
func (r Refs) TagNames() []string {
	names := make([]string, 0, len(r.Tags))

	for name := range r.Tags {
		names = append(names, name)
	}

	sort.Strings(names)

	return names
}

var gitHubURL = regexp.MustCompile(`^(?:https://github\.com/|git@github\.com:|ssh://git@github\.com/)([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+?)(?:\.git)?/?$`)

// GitHubRepository is the owner/name an address on github.com names, in one of its
// three forms (https, scp-like ssh, ssh URL).
func GitHubRepository(url string) (string, bool) {
	match := gitHubURL.FindStringSubmatch(strings.TrimSpace(url))

	if match == nil {
		return "", false
	}

	return match[1], true
}

// Resolve is an address as git takes it from the checkout: a relative path is the
// checkout's.
func Resolve(dir, url string) string {
	if strings.HasPrefix(url, "./") || strings.HasPrefix(url, "../") {
		return filepath.Clean(filepath.Join(dir, url))
	}

	return url
}

// Short is a commit's first seven characters.
func Short(sha string) string {
	if len(sha) > 7 {
		return sha[:7]
	}

	return sha
}

// Short8 is a commit's first eight characters, as the tags table shows them.
func Short8(sha string) string {
	if len(sha) > 8 {
		return sha[:8]
	}

	return sha
}
