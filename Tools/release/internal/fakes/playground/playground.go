// Package playground is a world the tool can run in for real with no risk: two bare
// repositories, origin.git and github.git, a checkout with both as remotes, a git
// configuration of its own with an SSH key that signs tags and commits, the played
// programs first in PATH, and a trial's settings whose remotes are folders.
package playground

import (
	"archive/zip"
	"context"
	"crypto/ed25519"
	"encoding/base64"
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"strings"

	"github.com/gritse/zutto/Tools/release/internal/run"
	"github.com/gritse/zutto/Tools/release/internal/settings"
	"github.com/gritse/zutto/Tools/release/internal/sparkle"
)

// Repository is the trial repository the playground stands for.
const Repository = "example/zutto-trial"

// Feed is its feed.
const Feed = "https://example.github.io/zutto-trial/appcast.xml"

// Options say how the playground is made.
type Options struct {
	Played  string // the played program, built
	Version string // MARKETING_VERSION of the first commit

	// On a Mac with the real tools: only gh is played, the archives are real ones,
	// Sparkle's tools are real, and the key file is given.
	Mac          bool
	SparkleBin   string
	Zips         string
	KeyFile      string
	AppFeed      string
	AppPublicKey string
}

// Playground is one made.
type Playground struct {
	Dir, Work, Origin, GitHub, Bin, SparkleBin, State, SettingsFile, KeyFile, Zips, Cache string
	Env                                                                                   []string
	Options                                                                               Options
}

// New makes a playground in an empty folder.
func New(dir string, options Options) (*Playground, error) {
	p, err := at(dir, options)

	if err != nil {
		return nil, err
	}

	return p, p.make()
}

// Open is a playground made before, to change it.
func Open(dir string) (*Playground, error) {
	p, err := at(dir, Options{})

	if err != nil {
		return nil, err
	}

	if _, err := os.Stat(p.Work); err != nil {
		return nil, fmt.Errorf("%s has no playground", dir)
	}

	p.environment()

	return p, nil
}

func at(dir string, options Options) (*Playground, error) {
	dir, err := filepath.Abs(dir)

	if err != nil {
		return nil, err
	}

	return &Playground{
		Dir:          dir,
		Work:         filepath.Join(dir, "work"),
		Origin:       filepath.Join(dir, "origin.git"),
		GitHub:       filepath.Join(dir, "github.git"),
		Bin:          filepath.Join(dir, "bin"),
		SparkleBin:   filepath.Join(dir, "sparkle"),
		State:        filepath.Join(dir, "gh-state.json"),
		SettingsFile: filepath.Join(dir, "settings.json"),
		KeyFile:      filepath.Join(dir, "test-key.txt"),
		Zips:         filepath.Join(dir, "zips"),
		Cache:        filepath.Join(dir, "cache", "gh-pages"),
		Options:      options,
	}, nil
}

func (p *Playground) environment() {
	p.Env = []string{
		"PATH=" + p.Bin + string(os.PathListSeparator) + os.Getenv("PATH"),
		"GIT_CONFIG_GLOBAL=" + filepath.Join(p.Dir, "gitconfig"),
		"GIT_CONFIG_NOSYSTEM=1",
		"HOME=" + p.Dir,
		"PLAYED_STATE=" + p.State,
		"GH_TOKEN=",
		"SPARKLE_BIN=",
	}
}

func (p *Playground) make() error {
	options := p.Options

	if options.Version == "" {
		options.Version = "0.1.1"
	}

	for _, folder := range []string{p.Bin, p.Zips, p.Work} {
		if err := os.MkdirAll(folder, 0o755); err != nil {
			return err
		}
	}

	if err := p.tools(); err != nil {
		return err
	}

	if err := p.keys(); err != nil {
		return err
	}

	p.environment()

	for _, step := range []func() error{p.gitConfig, func() error { return p.repositories(options.Version) }, p.state, p.settings} {
		if err := step(); err != nil {
			return err
		}
	}

	if !options.Mac {
		for _, version := range []struct {
			version string
			build   int
		}{{"0.1.1", 3}, {"0.1.2", 4}, {"0.1.3", 7}, {"0.1.4", 8}} {
			if err := p.MakeZip(version.version, version.build, Feed, ""); err != nil {
				return err
			}
		}
	}

	return nil
}

func (p *Playground) tools() error {
	if p.Options.Mac {
		p.SparkleBin = p.Options.SparkleBin
		p.Zips = p.Options.Zips

		return os.Symlink(p.Options.Played, filepath.Join(p.Bin, "gh"))
	}

	if err := os.MkdirAll(p.SparkleBin, 0o755); err != nil {
		return err
	}

	for _, name := range []string{"gh", "ditto", "codesign", "spctl", "xcrun", "plutil"} {
		if err := os.Symlink(p.Options.Played, filepath.Join(p.Bin, name)); err != nil {
			return err
		}
	}

	for _, name := range []string{"sign_update", "generate_keys"} {
		if err := os.Symlink(p.Options.Played, filepath.Join(p.SparkleBin, name)); err != nil {
			return err
		}
	}

	return nil
}

func (p *Playground) keys() error {
	if p.Options.KeyFile != "" {
		p.KeyFile = p.Options.KeyFile

		return nil
	}

	seed := make([]byte, ed25519.SeedSize)

	for index := range seed {
		seed[index] = byte(200 - index)
	}

	return os.WriteFile(p.KeyFile, []byte(base64.StdEncoding.EncodeToString(seed)+"\n"), 0o600)
}

// PublicKey is the key file's public half.
func (p *Playground) PublicKey() string {
	public, _ := sparkle.PublicKeyOfFile(p.KeyFile)

	return public
}

// Run runs a program in the playground's environment.
func (p *Playground) Run(dir string, argv ...string) (string, error) {
	result := run.Exec{}.Run(context.Background(), run.Command{Argv: argv, Dir: dir, Env: p.Env})

	if !result.OK() {
		return result.Out, fmt.Errorf("%s: %d %s%s", strings.Join(argv, " "), result.Status, result.Err, result.Out)
	}

	return result.Out, nil
}

// Git runs git in the checkout.
func (p *Playground) Git(arguments ...string) (string, error) {
	return p.Run(p.Work, append([]string{"git"}, arguments...)...)
}

func (p *Playground) gitConfig() error {
	key := filepath.Join(p.Dir, "signing-key")

	if _, err := p.Run(p.Dir, "ssh-keygen", "-q", "-t", "ed25519", "-N", "", "-C", "playground", "-f", key); err != nil {
		return err
	}

	public, err := os.ReadFile(key + ".pub")

	if err != nil {
		return err
	}

	if err := os.WriteFile(filepath.Join(p.Dir, "allowed-signers"), []byte("playground@example.com "+string(public)), 0o644); err != nil {
		return err
	}

	config := strings.Join([]string{
		"[user]",
		"\tname = Playground",
		"\temail = playground@example.com",
		"\tsigningkey = " + key + ".pub",
		"[gpg]",
		"\tformat = ssh",
		"[gpg \"ssh\"]",
		"\tallowedSignersFile = " + filepath.Join(p.Dir, "allowed-signers"),
		"[init]",
		"\tdefaultBranch = main",
		"[advice]",
		"\tdetachedHead = false",
		"",
	}, "\n")

	return os.WriteFile(filepath.Join(p.Dir, "gitconfig"), []byte(config), 0o644)
}

func (p *Playground) repositories(version string) error {
	for _, bare := range []string{p.Origin, p.GitHub} {
		if _, err := p.Run(p.Dir, "git", "init", "--quiet", "--bare", "--initial-branch=main", bare); err != nil {
			return err
		}
	}

	steps := [][]string{
		{"init", "--quiet", "--initial-branch=main"},
		{"remote", "add", "origin", "../origin.git"},
		{"remote", "add", "github", p.GitHub},
	}

	for _, step := range steps {
		if _, err := p.Git(step...); err != nil {
			return err
		}
	}

	return p.SetVersion(version)
}

// SetVersion commits a MARKETING_VERSION on main and pushes it to both remotes.
func (p *Playground) SetVersion(version string) error {
	if err := p.WriteVersion(version); err != nil {
		return err
	}

	for _, step := range [][]string{
		{"add", "-A"},
		{"commit", "--quiet", "-m", "Set the version to " + version},
		{"push", "--quiet", "origin", "main"},
		{"push", "--quiet", "github", "main"},
	} {
		if _, err := p.Git(step...); err != nil {
			return err
		}
	}

	return nil
}

// WriteVersion writes the project file with a MARKETING_VERSION.
func (p *Playground) WriteVersion(version string) error {
	folder := filepath.Join(p.Work, "Zutto.xcodeproj")

	if err := os.MkdirAll(folder, 0o755); err != nil {
		return err
	}

	text := "{\n  \"buildSettings\": {\n    \"MARKETING_VERSION\": \"" + version + "\",\n  }\n}\n"

	return os.WriteFile(filepath.Join(folder, "project.xcproj"), []byte(text), 0o644)
}

func (p *Playground) state() error {
	data, err := json.MarshalIndent(map[string]any{
		"repository": Repository, "github": p.GitHub, "zips": p.Zips, "attestation": "pass",
		"releases": []any{}, "runs": []any{}, "nextRunId": 100,
	}, "", "  ")

	if err != nil {
		return err
	}

	return os.WriteFile(p.State, data, 0o644)
}

// SetState changes the played gh's state.
func (p *Playground) SetState(change func(state map[string]any)) error {
	data, err := os.ReadFile(p.State)

	if err != nil {
		return err
	}

	state := map[string]any{}

	if err := json.Unmarshal(data, &state); err != nil {
		return err
	}

	change(state)

	if data, err = json.MarshalIndent(state, "", "  "); err != nil {
		return err
	}

	return os.WriteFile(p.State, data, 0o644)
}

func (p *Playground) settings() error {
	values := map[string]any{"repository": Repository, "feed": Feed, "key_file": p.KeyFile, "local_remotes": true}

	if p.Options.AppFeed != "" {
		values["app_feed"] = p.Options.AppFeed
	}

	if p.Options.AppPublicKey != "" {
		values["app_public_key"] = p.Options.AppPublicKey
	}

	data, err := json.MarshalIndent(values, "", "  ")

	if err != nil {
		return err
	}

	return os.WriteFile(p.SettingsFile, data, 0o644)
}

// Settings is the trial's settings, as the tool loads them.
func (p *Playground) Settings() (settings.Settings, error) {
	return settings.Load(p.SettingsFile)
}

// MakeZip writes Zutto-<version>.zip with an app whose Info.plist names a feed and
// the key file's public half (or another key), as the played Mac tools read it.
func (p *Playground) MakeZip(version string, build int, feed, publicKey string) error {
	if publicKey == "" {
		publicKey = p.PublicKey()
	}

	file, err := os.Create(filepath.Join(p.Zips, "Zutto-"+version+".zip"))

	if err != nil {
		return err
	}

	defer file.Close()

	archive := zip.NewWriter(file)
	plist := fmt.Sprintf(`<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleIdentifier</key>
	<string>com.secfolder.Zutto</string>
	<key>CFBundleShortVersionString</key>
	<string>%s</string>
	<key>CFBundleVersion</key>
	<string>%d</string>
	<key>LSMinimumSystemVersion</key>
	<string>27.0</string>
	<key>SUFeedURL</key>
	<string>%s</string>
	<key>SUPublicEDKey</key>
	<string>%s</string>
</dict>
</plist>
`, version, build, feed, publicKey)

	for name, text := range map[string]string{"Zutto.app/Contents/Info.plist": plist, "Zutto.app/Contents/MacOS/Zutto": "a program\n"} {
		writer, err := archive.Create(name)

		if err != nil {
			return err
		}

		if _, err := writer.Write([]byte(text)); err != nil {
			return err
		}
	}

	return archive.Close()
}

// Script writes run.sh, which opens the tool on the playground.
func (p *Playground) Script(tool string) (string, error) {
	var b strings.Builder

	b.WriteString("#!/bin/sh\n# Opens the release tool on the playground in " + p.Dir + ".\n")

	for _, variable := range p.Env {
		name, value, _ := strings.Cut(variable, "=")

		if name == "GH_TOKEN" || name == "SPARKLE_BIN" {
			b.WriteString("unset " + name + "\n")

			continue
		}

		b.WriteString("export " + name + "='" + strings.ReplaceAll(value, "'", `'\''`) + "'\n")
	}

	b.WriteString("exec '" + tool + "' --repository '" + p.Work + "' --settings '" + p.SettingsFile + "' --cache '" + p.Cache + "' --sparkle-bin '" + p.SparkleBin + "' \"$@\"\n")

	path := filepath.Join(p.Dir, "run.sh")

	return path, os.WriteFile(path, []byte(b.String()), 0o755)
}
