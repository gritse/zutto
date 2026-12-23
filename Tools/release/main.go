// zutto-release is Zutto's release tool: a terminal program that tags a release,
// starts the workflow that builds it, promotes it, and puts it into the appcast that
// the installed Zuttos read.
//
// # Building it
//
// It needs Go (on a Mac: brew install go), and is built in the repository:
//
//	go -C Tools/release build -o zutto-release .
//	Tools/release/zutto-release
//
// The built program is not committed. Its tests need Go alone:
//
//	go -C Tools/release vet ./...
//	go -C Tools/release test ./...
//	go -C Tools/release test -tags integration ./...   (real git, two bare repositories)
//
// # Running it
//
//	zutto-release [--repository <checkout>] [--cache <dir>] [--sparkle-bin <dir>] [--dry-run]
//
// It works on the checkout it is started in (or --repository), whose two remotes are
// origin and github; github must name gritse/zutto on github.com. It needs git, gh
// (logged in, or GH_TOKEN; it was tried with gh 2.108, and a gh without
// `gh attestation verify` cannot check a release), and, for
// the appcast, the Mac's ditto, codesign, spctl, xcrun and plutil, and Sparkle's
// sign_update and generate_keys: --sparkle-bin, else SPARKLE_BIN, else the newest
// SourcePackages/artifacts/sparkle/Sparkle/bin in Zutto's DerivedData (build Zutto in
// Xcode once).
//
// The first tab lists the tags of the checkout (L), origin (O) and github (G), with
// "!" where a place has another object under the name and "?" where it could not be
// read, each tag's release and the run of release.yml for the commit it names:
//
//	n  tags v<MARKETING_VERSION> on main's head, signed, when main is one commit on
//	   the checkout and both remotes and that tag is nowhere; pushes it to origin, then
//	   github
//	u  pushes a tag of the checkout to the remotes that lack it
//	w  starts release.yml on a tag that is on github and has no release
//	p  makes a prerelease a full release and GitHub's latest
//	l  makes a full release GitHub's latest
//	e  edits a release's notes in $VISUAL or $EDITOR: the part of its body above the
//	   line that begins with "Built from", which is also what the appcast shows
//	d  deletes a tag that has no release, a draft counting as one, and no run under
//	   way: on origin, then github, then in the checkout
//
// The second tab is the appcast, https://gritse.github.io/zutto/appcast.xml, served
// by GitHub Pages from the gh-pages branch. It has two slots: stable, the entry every
// Zutto reads, and beta, the entry a Zutto with auto-update-channel = beta reads.
// enter chooses a slot's release (stable refuses a prerelease; beta must be newer
// than stable), x sets it to none, and a applies: it reads each slot's release anew,
// downloads Zutto-<version>.zip, verifies its attestation (release.yml built it from
// the tag), checks the app's code signature, team, Gatekeeper, stapled ticket and
// Info.plist, and the pair's version and build number order; only then it signs the
// archives and the feed with the key that signs updates and shows what would change.
// y commits that to gh-pages, signed, and pushes it to origin, then github. GitHub
// Pages serve it within about ten minutes. The first Apply makes gh-pages; turn
// GitHub Pages on once afterwards: Settings, Pages, "Deploy from a branch",
// gh-pages, / (root).
//
// The key that signs updates is in the login Keychain, account zutto (made once with
// Sparkle's `generate_keys --account zutto`; its public half is
// ZUTTO_UPDATE_PUBLIC_KEY of the Release configuration). Nothing else ever signs a
// release's feed. macOS asks in a window, not in the terminal, before generate_keys
// and sign_update read it: "Always Allow" once spares the questions of every Apply.
//
// Every action shows the commands that would change something, as argument lists,
// before it runs them; --dry-run shows them and runs none. Every push goes to origin
// first, then github, and stops at the first remote that does not take it; the
// report says what each remote has, and the same action finishes the job later. The
// signing of a tag and of a commit, and the editor, get the terminal; every other
// program runs without one, so one that would ask for a password fails with its own
// message.
//
// The gh-pages checkout is a cache, ~/Library/Caches/zutto-release/gh-pages (or
// --cache): what it has that the remotes do not is thrown away.
//
// # A trial repository
//
//	zutto-release --settings <file.json> [--repository <checkout>]
//
// runs the same on another repository, to try the tool without touching Zutto's.
// The file names that repository and its feed, and a key file in place of the
// Keychain; a file that names Zutto's repository or feed is refused, and so is a
// checkout whose github remote is not the file's repository:
//
//	{
//	  "repository": "example/zutto-trial",
//	  "feed": "https://example.github.io/zutto-trial/appcast.xml",
//	  "key_file": "/path/to/test-key.txt",
//	  "branch": "main",
//	  "workflow": "release.yml",
//	  "app_feed": "https://gritse.github.io/zutto/appcast.xml",
//	  "app_public_key": "<the public key the app carries>",
//	  "local_remotes": false
//	}
//
// repository, feed and key_file are required. app_feed and app_public_key say what the
// app's Info.plist must say when the app on trial was built for another feed or key
// (the checks still run, with exact equality); local_remotes says both remotes are
// folders. No setting turns a check off. Every screen of a trial says TRIAL, and its
// cache is a folder of its own.
//
// # A test feed for a Debug build
//
//	zutto-release test-feed <folder> --key-file <file> [--url <base>] [--stable <version>] [--beta <version>] [--dry-run]
//
// writes <folder>/appcast.xml for trying an update by hand: each slot's archive is
// <folder>/Zutto-<version>.zip, its notes <folder>/Zutto-<version>.md when there is
// one; the feed names it at <base>/Zutto-<version>.zip (by default
// http://127.0.0.1:8377, where the folder is served:
// python3 -m http.server 8377 --bind 127.0.0.1 --directory <folder>). Only the code
// signature is checked; the app's SUFeedURL must be <base>/appcast.xml, which keeps a
// release build out of a test feed, and its SUPublicEDKey the key file's public half.
// The key is the file's (a base64 Ed25519 seed, as Sparkle's tools take it) and the
// Keychain is never read. Neither gh nor git is run.
package main

import (
	"context"
	"errors"
	"flag"
	"fmt"
	"os"
	"os/exec"
	"os/signal"
	"path/filepath"
	"strings"
	"syscall"

	tea "charm.land/bubbletea/v2"

	"github.com/gritse/zutto/Tools/release/internal/ops"
	"github.com/gritse/zutto/Tools/release/internal/run"
	"github.com/gritse/zutto/Tools/release/internal/settings"
	"github.com/gritse/zutto/Tools/release/internal/tui"
)

func main() {
	var err error

	if len(os.Args) > 1 && os.Args[1] == "test-feed" {
		err = testFeed(os.Args[2:])
	} else {
		err = release(os.Args[1:])
	}

	if errors.Is(err, flag.ErrHelp) {
		os.Exit(0)
	}

	if err != nil {
		fmt.Fprintln(os.Stderr, "zutto-release: "+err.Error())

		var usage usageError

		if errors.As(err, &usage) {
			os.Exit(2)
		}

		os.Exit(1)
	}
}

type usageError struct{ error }

func release(arguments []string) error {
	flags := flag.NewFlagSet("zutto-release", flag.ContinueOnError)
	repository := flags.String("repository", "", "the checkout (default: the git top level of this folder)")
	settingsFile := flags.String("settings", "", "a trial repository's settings (never for a release)")
	cache := flags.String("cache", "", "the gh-pages checkout (default: in the user's cache folder)")
	sparkleBin := flags.String("sparkle-bin", "", "Sparkle's bin folder (default: SPARKLE_BIN, else Zutto's DerivedData)")
	dryRun := flags.Bool("dry-run", false, "show every plan and run none of them")

	if err := flags.Parse(arguments); err != nil {
		return usageError{err}
	}

	if flags.NArg() != 0 {
		return usageError{fmt.Errorf("unexpected arguments: %s (test-feed is the only subcommand)", strings.Join(flags.Args(), " "))}
	}

	chosen := settings.Production()

	if *settingsFile != "" {
		loaded, err := settings.Load(*settingsFile)

		if err != nil {
			return err
		}

		chosen = loaded
	}

	top, err := checkout(*repository)

	if err != nil {
		return err
	}

	if *cache == "" {
		root, err := os.UserCacheDir()

		if err != nil {
			return fmt.Errorf("the cache folder is not known: %v (give --cache)", err)
		}

		*cache = chosen.Cache(filepath.Join(root, "zutto-release"))
	}

	home, _ := os.UserHomeDir()

	var program *tea.Program
	exec := run.Exec{Lend: func(cmd *exec.Cmd) error {
		done := make(chan error, 1)
		program.Send(tui.LendMsg(cmd, done))

		return <-done
	}}

	var runner run.Runner = exec

	if *dryRun {
		runner = run.ReadOnly{Inner: exec}
	}

	effects := &tui.RealEffects{Env: ops.Env{
		Runner:     runner,
		Settings:   chosen,
		Repository: top,
		Cache:      *cache,
		Home:       home,
		SparkleBin: *sparkleBin,
		DryRun:     *dryRun,
	}}

	program = tea.NewProgram(tui.New(effects))
	effects.Send = program.Send

	_, err = program.Run()

	return err
}

// checkout is the git top level of a folder, or of the current one.
func checkout(given string) (string, error) {
	folder := given

	if folder == "" {
		folder = "."
	}

	result := run.Exec{}.Run(context.Background(), run.Command{Argv: []string{"git", "-C", folder, "rev-parse", "--show-toplevel"}})

	if !result.OK() {
		return "", fmt.Errorf("%s is not in a git checkout: %s (give --repository)", folder, result.FirstLine())
	}

	return strings.TrimSpace(result.Out), nil
}

func testFeed(arguments []string) error {
	flags := flag.NewFlagSet("zutto-release test-feed", flag.ContinueOnError)
	keyFile := flags.String("key-file", "", "the private key, a base64 Ed25519 seed (required)")
	base := flags.String("url", ops.DefaultTestBase, "where the folder is served")
	stable := flags.String("stable", "", "the stable slot's version")
	beta := flags.String("beta", "", "the beta slot's version")
	sparkleBin := flags.String("sparkle-bin", "", "Sparkle's bin folder")
	dryRun := flags.Bool("dry-run", false, "every check and the diff; write nothing")

	var folder string

	if len(arguments) > 0 && !strings.HasPrefix(arguments[0], "-") {
		folder, arguments = arguments[0], arguments[1:]
	}

	if err := flags.Parse(arguments); err != nil {
		return usageError{err}
	}

	if folder == "" && flags.NArg() == 1 {
		folder = flags.Arg(0)
	} else if flags.NArg() != 0 || folder == "" {
		return usageError{errors.New("usage: zutto-release test-feed <folder> --key-file <file> [--url <base>] [--stable <version>] [--beta <version>] [--dry-run]")}
	}

	absolute, err := filepath.Abs(folder)

	if err != nil {
		return err
	}

	key := *keyFile

	if key != "" {
		if key, err = filepath.Abs(key); err != nil {
			return err
		}
	}

	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()

	home, _ := os.UserHomeDir()
	env := ops.Env{
		Runner:     run.Exec{},
		Settings:   settings.Production(),
		Home:       home,
		SparkleBin: *sparkleBin,
		DryRun:     *dryRun,
		Step:       printStep,
	}

	result, err := ops.TestFeed(ctx, env, ops.TestFeedOptions{Folder: absolute, KeyFile: key, Base: *base, Stable: *stable, Beta: *beta})

	if ops.Interrupted(err) {
		return errors.New("interrupted: nothing was written")
	}

	if err != nil {
		return err
	}

	switch {
	case result.Same:
		fmt.Println("The feed in " + absolute + " is that already: nothing changed.")
	case *dryRun:
		fmt.Print(result.Diff)
		fmt.Println("Dry run: nothing was written.")
	default:
		fmt.Print(result.Diff)
		fmt.Println("The feed in " + absolute + " is written.")
	}

	return nil
}

func printStep(step ops.Step) {
	switch step.State {
	case ops.Done:
		line := "✓ " + step.Title

		if step.Detail != "" {
			line += "  " + step.Detail
		}

		fmt.Println(line)
	case ops.Failed:
		fmt.Println("✗ " + step.Title)
	}
}
