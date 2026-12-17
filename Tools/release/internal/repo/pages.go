package repo

import "github.com/gritse/zutto/Tools/release/internal/run"

// Relation is how the two remotes' gh-pages stand.
type Relation int

const (
	Same         Relation = iota // both have the same commit
	None                         // neither has the branch
	OnlyOrigin                   // origin has it, github does not
	OnlyGitHub                   // github has it, origin does not
	OriginBehind                 // origin's is an ancestor of github's
	GitHubBehind                 // github's is an ancestor of origin's
	Diverged                     // neither is the other's ancestor
)

func (r Relation) String() string {
	return [...]string{"same", "none", "only origin", "only github", "origin is behind", "github is behind", "diverged"}[r]
}

// Pages is the two remotes' gh-pages and the commit the next feed is built on.
type Pages struct {
	Relation Relation
	Origin   string // "" when origin has no gh-pages
	GitHub   string // "" when github has no gh-pages
}

// Base is the commit the next feed is built on: the one both have, the only one, or
// the one that is ahead. Diverged and None have none.
func (p Pages) Base() string {
	switch p.Relation {
	case Same, OnlyOrigin, GitHubBehind:
		return p.Origin
	case OnlyGitHub, OriginBehind:
		return p.GitHub
	}

	return ""
}

// Published is the commit GitHub's Pages serve: github's.
func (p Pages) Published() string {
	return p.GitHub
}

// Behind is the remotes that lack the base, in the order of the pushes.
func (p Pages) Behind() []string {
	switch p.Relation {
	case OnlyOrigin, GitHubBehind:
		return []string{GitHub}
	case OnlyGitHub, OriginBehind:
		return []string{Origin}
	}

	return nil
}

// Branch is the branch the feed is served from.
const Branch = "gh-pages"

// InitCache makes the cache, a repository on gh-pages.
func InitCache(cache string) run.Command {
	return run.Command{Argv: []string{"git", "init", "--quiet", "--initial-branch=" + Branch, cache}}
}

// FetchPages brings a remote's gh-pages into the cache.
func FetchPages(cache, url, remote string) run.Command {
	return Git(cache, "fetch", "--quiet", "--no-tags", url, "+refs/heads/"+Branch+":refs/remotes/"+remote+"/"+Branch)
}

// IsAncestor exits 0 when a is an ancestor of b, 1 when it is not.
func IsAncestor(cache, a, b string) run.Command {
	return Git(cache, "merge-base", "--is-ancestor", a, b)
}

// HasFeed lists appcast.xml in a commit, or nothing.
func HasFeed(cache, commit string) run.Command {
	return Git(cache, "ls-tree", "--name-only", commit, "--", "appcast.xml")
}

// SetCache sets the cache's gh-pages to a commit, and its files to the commit's.
func SetCache(cache, commit string) []run.Command {
	return []run.Command{
		Git(cache, "checkout", "--quiet", "--force", "-B", Branch, commit),
		Git(cache, "clean", "--quiet", "-fdx"),
	}
}

// ResetCache sets the cache back to a commit after a commit or a push that failed.
func ResetCache(cache, commit string) []run.Command {
	return []run.Command{
		Git(cache, "reset", "--quiet", "--hard", commit),
		Git(cache, "clean", "--quiet", "-fdx"),
	}
}

// Commit makes the signed commit of the feed. It is lent the terminal.
func Commit(cache, message string) run.Command {
	command := Git(cache, "commit", "--quiet", "-S", "-m", message)
	command.Terminal = true
	command.Writes = true

	return command
}

// PushPages pushes a commit, or the cache's branch, to a remote's gh-pages.
func PushPages(cache, url, what string) run.Command {
	command := Git(cache, "push", "--quiet", url, what+":refs/heads/"+Branch)
	command.Writes = true

	return command
}
