// Package settings says which repository, feed and key the tool works with. A
// release has no settings: Production is constants. A settings file is for a trial
// repository alone, and one that names Zutto's repository or feed is refused.
package settings

import (
	"bytes"
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"regexp"
	"strings"
)

// Zutto's own, the only values a release runs with.
const (
	ZuttoRepository = "gritse/zutto"
	ZuttoFeed       = "https://gritse.github.io/zutto/appcast.xml"
	ZuttoTeam       = "2QN8MRJ9Q8"
	ZuttoAccount    = "zutto"
	ZuttoBranch     = "main"
	ZuttoWorkflow   = "release.yml"
	AppName         = "Zutto"
)

// Settings is what one run of the tool works with.
type Settings struct {
	Repository   string // owner/name on GitHub
	Feed         string // the feed's address, the one written
	Branch       string // the branch a tag is made on
	Workflow     string // the workflow started, and the one an attestation must name
	Team         string // the team that signs the app
	Account      string // the Keychain account of the key that signs updates; "" in a trial
	KeyFile      string // the private key, a file; a trial's alone
	AppFeed      string // what the app's SUFeedURL must be
	AppPublicKey string // what the app's SUPublicEDKey must be; "" is the signing key's public half
	LocalRemotes bool   // the remotes are folders: their addresses are not compared with Repository

	Trial bool   // read from a settings file
	File  string // that file
}

// Production is a release's settings.
func Production() Settings {
	return Settings{
		Repository: ZuttoRepository,
		Feed:       ZuttoFeed,
		Branch:     ZuttoBranch,
		Workflow:   ZuttoWorkflow,
		Team:       ZuttoTeam,
		Account:    ZuttoAccount,
		AppFeed:    ZuttoFeed,
	}
}

// file is the settings file. Unknown keys are refused.
type file struct {
	Repository   string `json:"repository"`
	Feed         string `json:"feed"`
	Branch       string `json:"branch"`
	Workflow     string `json:"workflow"`
	KeyFile      string `json:"key_file"`
	AppFeed      string `json:"app_feed"`
	AppPublicKey string `json:"app_public_key"`
	LocalRemotes bool   `json:"local_remotes"`
}

var repositoryName = regexp.MustCompile(`^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$`)

// Load reads a trial's settings file.
func Load(path string) (Settings, error) {
	data, err := os.ReadFile(path)

	if err != nil {
		return Settings{}, fmt.Errorf("the settings cannot be read: %v", err)
	}

	decoder := json.NewDecoder(bytes.NewReader(data))
	decoder.DisallowUnknownFields()

	var given file

	if err := decoder.Decode(&given); err != nil {
		return Settings{}, fmt.Errorf("the settings in %s cannot be read: %v", path, err)
	}

	if decoder.More() {
		return Settings{}, fmt.Errorf("the settings in %s have more than one JSON object", path)
	}

	given.Repository = strings.TrimSpace(given.Repository)
	given.Feed = strings.TrimSpace(given.Feed)

	switch {
	case given.Repository == "":
		return Settings{}, fmt.Errorf("the settings in %s name no repository", path)
	case !repositoryName.MatchString(given.Repository):
		return Settings{}, fmt.Errorf("the settings' repository is owner/name: %q", given.Repository)
	case IsZuttoRepository(given.Repository):
		return Settings{}, fmt.Errorf("the settings name %s, Zutto's own repository: a release runs without settings", given.Repository)
	case given.Feed == "":
		return Settings{}, fmt.Errorf("the settings in %s name no feed", path)
	case IsZuttoFeed(given.Feed):
		return Settings{}, fmt.Errorf("the settings name %s, Zutto's own feed: a trial writes a feed of its own", given.Feed)
	case strings.TrimSpace(given.KeyFile) == "":
		return Settings{}, fmt.Errorf("the settings in %s name no key_file: a trial is signed with a key file, never the Keychain's key", path)
	}

	keyFile := given.KeyFile

	if !filepath.IsAbs(keyFile) {
		keyFile = filepath.Join(filepath.Dir(path), keyFile)
	}

	absolute, err := filepath.Abs(path)

	if err != nil {
		absolute = path
	}

	settings := Settings{
		Repository:   given.Repository,
		Feed:         given.Feed,
		Branch:       or(given.Branch, ZuttoBranch),
		Workflow:     or(given.Workflow, ZuttoWorkflow),
		Team:         ZuttoTeam,
		KeyFile:      keyFile,
		AppFeed:      or(given.AppFeed, given.Feed),
		AppPublicKey: given.AppPublicKey,
		LocalRemotes: given.LocalRemotes,
		Trial:        true,
		File:         absolute,
	}

	return settings, nil
}

func or(value, fallback string) string {
	if strings.TrimSpace(value) == "" {
		return fallback
	}

	return strings.TrimSpace(value)
}

// IsZuttoRepository says whether a repository is Zutto's.
func IsZuttoRepository(repository string) bool {
	return strings.EqualFold(strings.TrimSuffix(strings.TrimSpace(repository), ".git"), ZuttoRepository)
}

// IsZuttoFeed says whether a feed's address is Zutto's own, or in its folder.
func IsZuttoFeed(feed string) bool {
	normal := strings.ToLower(strings.TrimSpace(feed))
	normal = strings.TrimPrefix(strings.TrimPrefix(normal, "https://"), "http://")

	return strings.HasPrefix(normal, "gritse.github.io/zutto/") || normal == "gritse.github.io/zutto"
}

// ArchiveName is the name of the release's app archive.
func (s Settings) ArchiveName(version string) string {
	return AppName + "-" + version + ".zip"
}

// AppBundle is the name of the app inside the archive.
func (s Settings) AppBundle() string {
	return AppName + ".app"
}

// ArchiveURL is where a release's archive is on GitHub.
func (s Settings) ArchiveURL(version string) string {
	return "https://github.com/" + s.Repository + "/releases/download/v" + version + "/" + s.ArchiveName(version)
}

// SignerWorkflow is the workflow an attestation must name.
func (s Settings) SignerWorkflow() string {
	return s.Repository + "/.github/workflows/" + s.Workflow
}

// Cache is the gh-pages checkout under the tool's cache folder: the release's, or a
// trial's own folder, never the release's.
func (s Settings) Cache(root string) string {
	if !s.Trial {
		return filepath.Join(root, "gh-pages")
	}

	return filepath.Join(root, "trial", strings.ReplaceAll(s.Repository, "/", "-"), "gh-pages")
}
