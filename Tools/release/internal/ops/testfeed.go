package ops

import (
	"bytes"
	"context"
	"errors"
	"io"
	"os"
	"path/filepath"
	"strings"

	"github.com/gritse/zutto/Tools/release/internal/appcast"
	"github.com/gritse/zutto/Tools/release/internal/sparkle"
	"github.com/gritse/zutto/Tools/release/internal/version"
)

// DefaultTestBase is where a test feed's folder is served from.
const DefaultTestBase = "http://127.0.0.1:8377"

// TestFeedOptions is test-feed's command line.
type TestFeedOptions struct {
	Folder  string
	KeyFile string
	Base    string
	Stable  string // a version, or ""
	Beta    string
}

// TestFeedResult is what test-feed did.
type TestFeedResult struct {
	Diff    string
	Same    bool
	Written bool
}

// TestFeed writes the feed a Debug build reads, for trying an update by hand: the
// archives are in the folder already, only their code signature is checked, the key
// is a file, the app's feed must be the folder's, and neither gh nor git is run but
// for the diff. A dry run writes nothing.
func TestFeed(ctx context.Context, env Env, options TestFeedOptions) (TestFeedResult, error) {
	var outcome TestFeedResult

	if options.Stable == "" && options.Beta == "" {
		return outcome, failf("name the slots: --stable <version>, --beta <version>, or both")
	}

	for _, v := range []string{options.Stable, options.Beta} {
		if v != "" && !version.Valid(v) {
			return outcome, failf("%q is not a version of numbers and dots", v)
		}
	}

	if info, err := os.Stat(options.Folder); err != nil || !info.IsDir() {
		return outcome, failf("no folder at %s", options.Folder)
	}

	if options.KeyFile == "" {
		return outcome, failf("test-feed needs --key-file: a test feed is never signed with the Keychain's key")
	}

	base := strings.TrimSuffix(options.Base, "/")

	if base == "" {
		base = DefaultTestBase
	}

	written := base + "/appcast.xml"

	step := env.begin("Find the tools")

	for _, name := range []string{"ditto", "codesign", "plutil"} {
		if _, ok := env.Runner.Which(name); !ok {
			return outcome, step.fail(failf("%s is needed and is not found", name))
		}
	}

	tools, err := sparkle.Find(env.SparkleBin, env.getenv("SPARKLE_BIN"), env.Home)

	if err != nil {
		return outcome, step.fail(Failure{Text: err.Error()})
	}

	step.done(tools.Dir)

	step = env.begin("Read the key file's public half")
	public, err := sparkle.PublicKeyOfFile(options.KeyFile)

	if err != nil {
		return outcome, step.fail(Failure{Text: err.Error()})
	}

	step.done(public)

	key := appKey{key: sparkle.Key{File: options.KeyFile}, public: public, appPublic: public}

	work, err := env.workFolder()

	if err != nil {
		return outcome, err
	}

	defer os.RemoveAll(work)

	feedPath := filepath.Join(options.Folder, "appcast.xml")
	var before appcast.Feed
	oldData, err := os.ReadFile(feedPath)

	switch {
	case err == nil:
		if before, err = appcast.Parse(oldData); err != nil {
			return outcome, failf("%s: %v", feedPath, err)
		}
	case errors.Is(err, os.ErrNotExist):
		oldData = nil
	default:
		return outcome, failf("%s cannot be read: %v", feedPath, err)
	}

	var entries []SlotEntry

	for _, slot := range []struct{ name, version string }{{"stable", options.Stable}, {"beta", options.Beta}} {
		if slot.version == "" {
			continue
		}

		entry, err := testSlot(ctx, env, work, options.Folder, base, written, slot.name, slot.version, key)

		if err != nil {
			return outcome, err
		}

		entries = append(entries, entry)
	}

	step = env.begin("Check the pair")

	if err := checkPair(entries, before); err != nil {
		return outcome, step.fail(err)
	}

	step.done("")

	for index := range entries {
		slot := &entries[index]
		step := env.begin("Sign %s", filepath.Base(slot.Archive))
		result, err := env.must(ctx, tools.SignArchive(key.key, slot.Archive), "%s cannot be signed", filepath.Base(slot.Archive))

		if err != nil {
			return outcome, step.fail(err)
		}

		slot.Entry.Signature = strings.TrimSpace(result.Out)
		step.done("")
	}

	review := Review{Entries: entries, Before: before, Work: work}

	step = env.begin("Write the feed")
	var stable, beta *appcast.Entry

	for index := range entries {
		if entries[index].Slot == "stable" {
			stable = &entries[index].Entry
		} else {
			beta = &entries[index].Entry
		}
	}

	data, err := appcast.Build(env.Settings.Repository, entries[len(entries)-1].BundleID, stable, beta, before)

	if err != nil {
		return outcome, step.fail(Failure{Text: "the appcast refuses it: " + err.Error()})
	}

	review.Feed = filepath.Join(work, "appcast.xml")

	if err := os.WriteFile(review.Feed, data, 0o644); err != nil {
		return outcome, step.fail(failf("the feed cannot be written: %v", err))
	}

	step.done("")

	step = env.begin("Sign the feed and verify it")

	if _, err := env.must(ctx, tools.SignFeed(key.key, review.Feed), "the feed cannot be signed"); err != nil {
		return outcome, step.fail(err)
	}

	if _, err := env.must(ctx, tools.VerifyFeed(key.key, review.Feed), "the feed's signature does not verify"); err != nil {
		return outcome, step.fail(err)
	}

	step.done("")

	signed, err := os.ReadFile(review.Feed)

	if err != nil {
		return outcome, failf("the signed feed cannot be read: %v", err)
	}

	if bytes.Equal(signed, oldData) {
		outcome.Same = true

		return outcome, nil
	}

	outcome.Diff = UnifiedDiff(feedPath, "new", string(oldData), string(signed))

	if env.DryRun {
		return outcome, nil
	}

	if err := writeAtomically(feedPath, signed); err != nil {
		return outcome, failf("the feed cannot be written to %s: %v", feedPath, err)
	}

	outcome.Written = true

	return outcome, nil
}

// testSlot checks a test feed's archive: its code signature, and its Info.plist,
// which must name the folder's feed and the key file's public half.
func testSlot(ctx context.Context, env Env, work, folder, base, written, slot, v string, key appKey) (SlotEntry, error) {
	name := env.Settings.ArchiveName(v)
	source := filepath.Join(folder, name)
	entry := SlotEntry{Slot: slot, Tag: version.Tag(v)}
	label := slot + " " + v

	step := env.begin("%s: copy %s", label, name)
	into := filepath.Join(work, slot)

	if err := os.MkdirAll(into, 0o755); err != nil {
		return entry, step.fail(failf("%v", err))
	}

	archive := filepath.Join(into, name)

	if err := copyFile(source, archive); err != nil {
		return entry, step.fail(failf("no %s in %s", name, folder))
	}

	info, _ := os.Stat(archive)
	step.done("")

	app, err := checkApp(ctx, env, label, archive, filepath.Join(into, "unpacked"), false)

	if err != nil {
		return entry, err
	}

	plist, err := checkInfo(ctx, env, label, app, v, written, written, key.appPublic)

	if err != nil {
		return entry, err
	}

	notes := ""

	if data, err := os.ReadFile(filepath.Join(folder, appcastNotesName(v))); err == nil {
		notes = string(data)
	}

	build, _ := version.Build(plist.Build)
	entry.Archive = archive
	entry.BundleID = plist.BundleID
	entry.Entry = appcast.Entry{
		Version:       v,
		Build:         build,
		Beta:          slot == "beta",
		MinimumSystem: plist.MinimumSystem,
		URL:           base + "/" + name,
		Length:        info.Size(),
		Notes:         notes,
		Date:          appcast.Date(env.now()),
	}

	return entry, nil
}

func appcastNotesName(v string) string {
	return "Zutto-" + v + ".md"
}

func copyFile(from, to string) error {
	in, err := os.Open(from)

	if err != nil {
		return err
	}

	defer in.Close()

	out, err := os.Create(to)

	if err != nil {
		return err
	}

	if _, err := io.Copy(out, in); err != nil {
		out.Close()

		return err
	}

	return out.Close()
}

func writeAtomically(path string, data []byte) error {
	temporary, err := os.CreateTemp(filepath.Dir(path), ".appcast-*")

	if err != nil {
		return err
	}

	if _, err := temporary.Write(data); err != nil {
		temporary.Close()
		os.Remove(temporary.Name())

		return err
	}

	if err := temporary.Close(); err != nil {
		os.Remove(temporary.Name())

		return err
	}

	if err := os.Chmod(temporary.Name(), 0o644); err != nil {
		os.Remove(temporary.Name())

		return err
	}

	return os.Rename(temporary.Name(), path)
}
