package ops

import (
	"context"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"time"

	"github.com/gritse/zutto/Tools/release/internal/appcast"
	"github.com/gritse/zutto/Tools/release/internal/github"
	"github.com/gritse/zutto/Tools/release/internal/project"
	"github.com/gritse/zutto/Tools/release/internal/repo"
	"github.com/gritse/zutto/Tools/release/internal/settings"
)

// RemoteState is what one remote has, as last read.
type RemoteState struct {
	Name    string
	URL     string // its fetch address, a relative one resolved
	PushURL string
	Reached bool
	Err     string // why it could not be read
	Refs    repo.Refs
}

// Has is the tag a remote has, if it has it.
func (r RemoteState) Has(tag string) (repo.TagRef, bool) {
	ref, ok := r.Refs.Tags[tag]

	return ref, ok
}

// PagesState is the two remotes' gh-pages and the feed published on them.
type PagesState struct {
	repo.Pages
	Err     string       // why the relation is not known
	Feed    appcast.Feed // the published feed: github's, else origin's
	HasFeed bool
	FeedErr string
}

// Snapshot is everything the screens show, read at once.
type Snapshot struct {
	Settings   settings.Settings
	DryRun     bool
	Repository string
	Branch     string
	Read       time.Time

	Head    string // the branch's commit in the checkout
	HeadErr string

	Version    string // MARKETING_VERSION at Head
	VersionErr string

	Local    []repo.LocalTag
	LocalErr string

	Origin RemoteState
	GitHub RemoteState
	URLErr string // why nothing may be pushed or asked of gh

	Releases    []github.Release
	ReleasesErr string

	Runs    []github.Run
	RunsErr string

	Pages PagesState
}

// Remote is a remote's state by name.
func (s Snapshot) Remote(name string) RemoteState {
	if name == repo.Origin {
		return s.Origin
	}

	return s.GitHub
}

// LocalTag is a tag of the checkout, if it has it.
func (s Snapshot) LocalTag(name string) (repo.LocalTag, bool) {
	for _, tag := range s.Local {
		if tag.Name == name {
			return tag, true
		}
	}

	return repo.LocalTag{}, false
}

// Release is a tag's release, if it has one.
func (s Snapshot) Release(tag string) (github.Release, bool) {
	for _, release := range s.Releases {
		if release.TagName == tag {
			return release, true
		}
	}

	return github.Release{}, false
}

// Latest is GitHub's latest release, if there is one.
func (s Snapshot) Latest() (github.Release, bool) {
	for _, release := range s.Releases {
		if release.IsLatest {
			return release, true
		}
	}

	return github.Release{}, false
}

// Load reads everything, each failure recorded and none stopping the rest.
func Load(ctx context.Context, env Env) Snapshot {
	s := Snapshot{
		Settings:   env.Settings,
		DryRun:     env.DryRun,
		Repository: env.Repository,
		Branch:     env.Settings.Branch,
		Read:       env.now(),
	}

	if head, err := readHead(ctx, env); err != nil {
		s.HeadErr = err.Error()
	} else {
		s.Head = head
	}

	if result, err := env.must(ctx, repo.Tags(env.Repository), "the checkout's tags cannot be read"); err != nil {
		s.LocalErr = err.Error()
	} else {
		s.Local = repo.ParseTags(result.Out)
	}

	s.Origin = readRemote(ctx, env, repo.Origin)
	s.GitHub = readRemote(ctx, env, repo.GitHub)

	if s.Head != "" {
		if version, err := readVersion(ctx, env, s.Head); err != nil {
			s.VersionErr = err.Error()
		} else {
			s.Version = version
		}
	} else {
		s.VersionErr = "the version is not read: " + s.HeadErr
	}

	if err := checkAddresses(env, s.Origin, s.GitHub); err != nil {
		s.URLErr = err.Error()
	}

	if result, err := env.must(ctx, github.ListReleases(env.Settings.Repository), "gh cannot list the releases"); err != nil {
		s.ReleasesErr = err.Error()
	} else if releases, err := github.ParseReleases(result.Out); err != nil {
		s.ReleasesErr = err.Error()
	} else {
		s.Releases = releases
	}

	if result, err := env.must(ctx, github.ListRuns(env.Settings.Repository, env.Settings.Workflow), "gh cannot list the runs"); err != nil {
		s.RunsErr = err.Error()
	} else if runs, err := github.ParseRuns(result.Out); err != nil {
		s.RunsErr = err.Error()
	} else {
		s.Runs = runs
	}

	s.Pages = BringPages(ctx, env, s.Origin, s.GitHub)

	return s
}

func readHead(ctx context.Context, env Env) (string, error) {
	result, err := env.must(ctx, repo.Head(env.Repository, env.Settings.Branch), "the checkout has no branch %s", env.Settings.Branch)

	if err != nil {
		return "", err
	}

	return strings.TrimSpace(result.Out), nil
}

func readVersion(ctx context.Context, env Env, head string) (string, error) {
	result, err := env.must(ctx, repo.Show(env.Repository, head, project.Path), "%s cannot be read at %s", project.Path, repo.Short(head))

	if err != nil {
		return "", err
	}

	return project.MarketingVersion(result.Out)
}

// readRemote is what a remote has, and its addresses.
func readRemote(ctx context.Context, env Env, name string) RemoteState {
	state := RemoteState{Name: name}

	if result, err := env.must(ctx, repo.URL(env.Repository, name, false), "the checkout has no remote %s", name); err != nil {
		state.Err = err.Error()

		return state
	} else {
		state.URL = repo.Resolve(env.Repository, strings.TrimSpace(result.Out))
	}

	if result, err := env.must(ctx, repo.URL(env.Repository, name, true), "the checkout has no push address for %s", name); err != nil {
		state.Err = err.Error()

		return state
	} else {
		state.PushURL = repo.Resolve(env.Repository, strings.TrimSpace(result.Out))
	}

	result, err := env.run(ctx, repo.LsRemote(env.Repository, name))

	if err != nil {
		state.Err = name + " cannot be reached: interrupted"

		return state
	}

	if !result.OK() {
		state.Err = name + " cannot be reached: " + result.FirstLine()

		return state
	}

	state.Reached = true
	state.Refs = repo.ParseLsRemote(result.Out)

	return state
}

// checkAddresses is the rule of the remotes: github names the repository on
// github.com, fetch and push alike. A trial whose remotes are folders has two
// folders, never an address on a network.
func checkAddresses(env Env, origin, gitHub RemoteState) error {
	if env.Settings.LocalRemotes {
		for _, remote := range []RemoteState{origin, gitHub} {
			for _, url := range []string{remote.URL, remote.PushURL} {
				if url != "" && !isFolder(url) {
					return failf("the settings say the remotes are folders, and %s is %s: nothing is pushed", remote.Name, url)
				}
			}
		}

		return nil
	}

	for _, url := range []string{gitHub.URL, gitHub.PushURL} {
		if url == "" {
			continue
		}

		named, ok := repo.GitHubRepository(url)

		if !ok || !strings.EqualFold(named, env.Settings.Repository) {
			return failf("the github remote is %s, not %s on github.com: nothing is pushed and gh is not asked", url, env.Settings.Repository)
		}
	}

	if gitHub.URL == "" {
		return failf("the checkout has no github remote: nothing is pushed and gh is not asked")
	}

	return nil
}

func isFolder(url string) bool {
	return strings.HasPrefix(url, "/") || strings.HasPrefix(url, "file://")
}

// BringPages brings both remotes' gh-pages into the cache, without changing them,
// and says how they stand and what feed is published.
func BringPages(ctx context.Context, env Env, origin, gitHub RemoteState) PagesState {
	state := PagesState{}

	if !origin.Reached || !gitHub.Reached {
		state.Err = "gh-pages is not known: a remote cannot be reached"

		return state
	}

	if err := ensureCache(ctx, env); err != nil {
		state.Err = err.Error()

		return state
	}

	state.Origin = origin.Refs.Heads[repo.Branch]
	state.GitHub = gitHub.Refs.Heads[repo.Branch]

	for _, remote := range []RemoteState{origin, gitHub} {
		if remote.Refs.Heads[repo.Branch] == "" {
			continue
		}

		if _, err := env.must(ctx, repo.FetchPages(env.Cache, remote.URL, remote.Name), "%s's gh-pages cannot be fetched", remote.Name); err != nil {
			state.Err = err.Error()

			return state
		}
	}

	relation, err := relate(ctx, env, state.Origin, state.GitHub)

	if err != nil {
		state.Err = err.Error()

		return state
	}

	state.Relation = relation

	shown := state.GitHub

	if shown == "" {
		shown = state.Origin
	}

	if shown != "" {
		feed, has, err := readFeed(ctx, env, shown)

		state.Feed, state.HasFeed = feed, has

		if err != nil {
			state.FeedErr = err.Error()
		}
	}

	return state
}

func ensureCache(ctx context.Context, env Env) error {
	if _, err := os.Stat(filepath.Join(env.Cache, ".git")); err == nil {
		return nil
	}

	if err := os.MkdirAll(filepath.Dir(env.Cache), 0o755); err != nil {
		return failf("the cache folder cannot be made: %v", err)
	}

	_, err := env.must(ctx, repo.InitCache(env.Cache), "the gh-pages cache cannot be made in %s", env.Cache)

	return err
}

func relate(ctx context.Context, env Env, origin, gitHub string) (repo.Relation, error) {
	switch {
	case origin == "" && gitHub == "":
		return repo.None, nil
	case gitHub == "":
		return repo.OnlyOrigin, nil
	case origin == "":
		return repo.OnlyGitHub, nil
	case origin == gitHub:
		return repo.Same, nil
	}

	if behind, err := ancestor(ctx, env, origin, gitHub); err != nil {
		return 0, err
	} else if behind {
		return repo.OriginBehind, nil
	}

	if behind, err := ancestor(ctx, env, gitHub, origin); err != nil {
		return 0, err
	} else if behind {
		return repo.GitHubBehind, nil
	}

	return repo.Diverged, nil
}

func ancestor(ctx context.Context, env Env, a, b string) (bool, error) {
	result, err := env.run(ctx, repo.IsAncestor(env.Cache, a, b))

	if err != nil {
		return false, err
	}

	switch result.Status {
	case 0:
		return true, nil
	case 1:
		return false, nil
	}

	return false, failf("git cannot tell how origin's and github's gh-pages stand: %s", result.FirstLine())
}

// readFeed is the feed of a gh-pages commit; a commit without appcast.xml has an
// empty feed.
func readFeed(ctx context.Context, env Env, commit string) (appcast.Feed, bool, error) {
	data, has, err := feedBytes(ctx, env, commit)

	if err != nil || !has {
		return appcast.Feed{}, has, err
	}

	feed, err := appcast.Parse(data)

	if err != nil {
		return appcast.Feed{}, true, failf("the feed at gh-pages %s: %v", repo.Short(commit), err)
	}

	return feed, true, nil
}

func feedBytes(ctx context.Context, env Env, commit string) ([]byte, bool, error) {
	listed, err := env.must(ctx, repo.HasFeed(env.Cache, commit), "gh-pages %s cannot be read", repo.Short(commit))

	if err != nil {
		return nil, false, err
	}

	if strings.TrimSpace(listed.Out) == "" {
		return nil, false, nil
	}

	shown, err := env.must(ctx, repo.Show(env.Cache, commit, "appcast.xml"), "the feed at gh-pages %s cannot be read", repo.Short(commit))

	if err != nil {
		return nil, false, err
	}

	return []byte(shown.Out), true, nil
}

// requireGitHub refuses an action that pushes or asks gh when the remotes are not
// what they must be.
func requireGitHub(env Env, origin, gitHub RemoteState) error {
	return checkAddresses(env, origin, gitHub)
}

// mains says where each main is, for a refusal.
func mains(branch, local string, origin, gitHub RemoteState) string {
	where := func(sha string) string {
		if sha == "" {
			return "nowhere"
		}

		return repo.Short(sha)
	}

	return fmt.Sprintf("%s is %s here, %s on origin, %s on github", branch, where(local), where(origin.Refs.Heads[branch]), where(gitHub.Refs.Heads[branch]))
}
