package ops

import (
	"bytes"
	"context"
	"fmt"
	"os"
	"path/filepath"
	"strings"

	"github.com/gritse/zutto/Tools/release/internal/appcast"
	"github.com/gritse/zutto/Tools/release/internal/github"
	"github.com/gritse/zutto/Tools/release/internal/macapp"
	"github.com/gritse/zutto/Tools/release/internal/repo"
	"github.com/gritse/zutto/Tools/release/internal/run"
	"github.com/gritse/zutto/Tools/release/internal/sparkle"
	"github.com/gritse/zutto/Tools/release/internal/version"
)

// Case is what Apply would do.
type Case int

const (
	Commit  Case = iota // the feed changes: a commit, pushed to both
	Bring               // the feed is the same and a remote is behind: push the base to it
	Nothing             // the feed is the same and both have it
)

// SlotEntry is a slot's release as Prepare found it.
type SlotEntry struct {
	Slot     string // "stable" or "beta"
	Tag      string
	Entry    appcast.Entry
	BundleID string
	Archive  string
}

// Review is what Apply would publish, for the maintainer to read before saying yes.
type Review struct {
	Stable, Beta string // the slots' tags; "" is none
	Entries      []SlotEntry
	Before       appcast.Feed
	Warnings     []string
	Diff         string
	Pages        repo.Pages
	Base         string
	Case         Case
	Message      string
	Plan         Plan
	Work         string
	Feed         string // the signed feed in Work
	OriginURL    string
	GitHubURL    string
}

// appKey is the key a feed is signed with and what the app must carry.
type appKey struct {
	key       sparkle.Key
	public    string // the signing key's public half
	appPublic string // what the app's SUPublicEDKey must be
}

// Prepare does every check of Apply for the pending slots, signs nothing before all
// of them passed for both slots, then signs the archives and the feed in a work
// folder and says what would change. It changes nothing but the work folder and the
// cache.
func Prepare(ctx context.Context, env Env, stableTag, betaTag string) (review Review, err error) {
	review = Review{Stable: stableTag, Beta: betaTag}

	if review.Work, err = env.workFolder(); err != nil {
		return review, err
	}

	defer func() {
		if err != nil {
			os.RemoveAll(review.Work)
			review.Work = ""
		}
	}()

	tools, err := findTools(env)

	if err != nil {
		return review, err
	}

	key, err := readKey(ctx, env, tools)

	if err != nil {
		return review, err
	}

	if err := preparePages(ctx, env, &review); err != nil {
		return review, err
	}

	for _, slot := range []struct{ name, tag string }{{"stable", stableTag}, {"beta", betaTag}} {
		if slot.tag == "" {
			continue
		}

		entry, err := checkRelease(ctx, env, review.Work, slot.name, slot.tag, key)

		if err != nil {
			return review, err
		}

		review.Entries = append(review.Entries, entry)
	}

	step := env.begin("Check the pair")

	if err := checkPair(review.Entries, review.Before); err != nil {
		return review, step.fail(err)
	}

	step.done("")

	// Only now, with every check passed, is anything signed.
	for index := range review.Entries {
		slot := &review.Entries[index]
		step := env.begin("Sign %s", filepath.Base(slot.Archive))
		result, err := env.must(ctx, tools.SignArchive(key.key, slot.Archive), "%s cannot be signed", filepath.Base(slot.Archive))

		if err != nil {
			return review, step.fail(err)
		}

		slot.Entry.Signature = strings.TrimSpace(result.Out)
		step.done("")
	}

	if err := writeFeed(ctx, env, tools, key, &review); err != nil {
		return review, err
	}

	review.Plan = applyPlan(env, review)

	return review, nil
}

func findTools(env Env) (sparkle.Tools, error) {
	step := env.begin("Find the tools")

	for _, name := range []string{"gh", "git", "ditto", "codesign", "spctl", "xcrun", "plutil"} {
		if _, ok := env.Runner.Which(name); !ok {
			return sparkle.Tools{}, step.fail(failf("%s is needed and is not found", name))
		}
	}

	tools, err := sparkle.Find(env.SparkleBin, env.getenv("SPARKLE_BIN"), env.Home)

	if err != nil {
		return sparkle.Tools{}, step.fail(Failure{Text: err.Error()})
	}

	step.done(tools.Dir)

	return tools, nil
}

// readKey is the key that signs: the Keychain's for a release, the key file's for a
// trial, never the other way.
func readKey(ctx context.Context, env Env, tools sparkle.Tools) (appKey, error) {
	step := env.begin("Read the signing key's public half")
	var key appKey

	if env.Settings.Trial {
		public, err := sparkle.PublicKeyOfFile(env.Settings.KeyFile)

		if err != nil {
			return key, step.fail(Failure{Text: err.Error()})
		}

		key = appKey{key: sparkle.Key{File: env.Settings.KeyFile}, public: public}
	} else {
		result, err := env.must(ctx, tools.PublicKey(env.Settings.Account), "the Keychain has no key that signs updates, account %s", env.Settings.Account)

		if err != nil {
			return key, step.fail(err)
		}

		key = appKey{key: sparkle.Key{Account: env.Settings.Account}, public: strings.TrimSpace(result.Out)}
	}

	key.appPublic = key.public

	if env.Settings.AppPublicKey != "" {
		key.appPublic = env.Settings.AppPublicKey
	}

	step.done(key.public)

	return key, nil
}

// preparePages brings gh-pages, refuses two that diverged, and sets the cache to the
// base, the commit the feed is built on.
func preparePages(ctx context.Context, env Env, review *Review) error {
	step := env.begin("Bring gh-pages from both remotes")
	origin := readRemote(ctx, env, repo.Origin)
	gitHub := readRemote(ctx, env, repo.GitHub)

	if ctx.Err() != nil {
		return step.fail(errInterrupted)
	}

	for _, remote := range []RemoteState{origin, gitHub} {
		if !remote.Reached {
			return step.fail(failf("%s", remote.Err))
		}
	}

	if err := requireGitHub(env, origin, gitHub); err != nil {
		return step.fail(err)
	}

	review.OriginURL, review.GitHubURL = origin.PushURL, gitHub.PushURL

	pages := BringPages(ctx, env, origin, gitHub)

	if ctx.Err() != nil {
		return step.fail(errInterrupted)
	}

	if pages.Err != "" {
		return step.fail(failf("%s", pages.Err))
	}

	if pages.Relation == repo.Diverged {
		return step.fail(failf("origin's gh-pages (%s) and github's (%s) diverged: neither has the other's commit. Set one to the other by hand, then apply", repo.Short(pages.Origin), repo.Short(pages.GitHub)))
	}

	review.Pages = pages.Pages
	review.Base = pages.Base()

	if review.Base == "" {
		if err := os.RemoveAll(env.Cache); err != nil {
			return step.fail(failf("the cache %s cannot be emptied: %v", env.Cache, err))
		}

		if err := ensureCache(ctx, env); err != nil {
			return step.fail(err)
		}

		step.done("no remote has gh-pages: this Apply starts it")

		return nil
	}

	for _, command := range repo.SetCache(env.Cache, review.Base) {
		if _, err := env.must(ctx, command, "the cache cannot be set to gh-pages %s", repo.Short(review.Base)); err != nil {
			return step.fail(err)
		}
	}

	feed, _, err := readFeed(ctx, env, review.Base)

	if err != nil {
		return step.fail(err)
	}

	review.Before = feed
	step.done(pages.Relation.String() + " · " + repo.Short8(review.Base))

	return nil
}

// checkRelease is steps 4 to 12 for one slot: the release read anew, its archive
// downloaded, its attestation, the app's signature, team, Gatekeeper, ticket and
// Info.plist. Nothing is signed.
func checkRelease(ctx context.Context, env Env, work, slot, tag string, key appKey) (SlotEntry, error) {
	entry := SlotEntry{Slot: slot, Tag: tag}
	v, ok := version.OfTag(tag)

	if !ok {
		return entry, failf("%s is not a tag of a version", tag)
	}

	name := env.Settings.ArchiveName(v)

	step := env.begin("%s %s: read the release", slot, tag)
	result, err := env.must(ctx, github.ViewRelease(env.Settings.Repository, tag), "the release %s cannot be read", tag)

	if err != nil {
		return entry, step.fail(err)
	}

	view, err := github.ParseView(result.Out)

	if err != nil {
		return entry, step.fail(Failure{Text: err.Error()})
	}

	switch _, has := view.Asset(name); {
	case view.IsDraft:
		return entry, step.fail(failf("%s is a draft", tag))
	case slot == "stable" && view.IsPrerelease:
		return entry, step.fail(failf("%s is a prerelease: stable takes a full release (promote it in tab 1, p)", tag))
	case !has:
		return entry, step.fail(failf("the release %s has no %s", tag, name))
	}

	step.done("")

	folder := filepath.Join(work, slot)

	if err := os.MkdirAll(folder, 0o755); err != nil {
		return entry, failf("%s cannot be made: %v", folder, err)
	}

	archive := filepath.Join(folder, name)
	step = env.begin("%s %s: download %s", slot, tag, name)

	if _, err := env.must(ctx, github.Download(env.Settings.Repository, tag, name, folder), "%s cannot be downloaded from the release %s", name, tag); err != nil {
		return entry, step.fail(err)
	}

	info, err := os.Stat(archive)

	if err != nil {
		return entry, step.fail(failf("the release %s has no %s", tag, name))
	}

	step.done("")

	step = env.begin("%s %s: verify the attestation", slot, tag)

	if _, err := env.must(ctx, github.VerifyAttestation(archive, env.Settings.Repository, env.Settings.SignerWorkflow(), tag),
		"%s has no attestation that %s built it from %s", name, env.Settings.Workflow, tag); err != nil {
		return entry, step.fail(err)
	}

	step.done("")

	app, err := checkApp(ctx, env, slot+" "+tag, archive, filepath.Join(folder, "unpacked"), true)

	if err != nil {
		return entry, err
	}

	plist, err := checkInfo(ctx, env, slot+" "+tag, app, v, env.Settings.Feed, env.Settings.AppFeed, key.appPublic)

	if err != nil {
		return entry, err
	}

	build, _ := version.Build(plist.Build)
	entry.Archive = archive
	entry.BundleID = plist.BundleID
	entry.Entry = appcast.Entry{
		Version:       v,
		Build:         build,
		Beta:          slot == "beta",
		MinimumSystem: plist.MinimumSystem,
		URL:           env.Settings.ArchiveURL(v),
		Length:        info.Size(),
		Notes:         github.NotesOf(view.Body),
		Date:          appcast.Date(env.now()),
	}

	return entry, nil
}

// checkApp is steps 7 to 11: unpack, code signature, and for a release the team,
// Gatekeeper and the ticket.
func checkApp(ctx context.Context, env Env, label, archive, unpacked string, full bool) (string, error) {
	name := filepath.Base(archive)
	step := env.begin("%s: unpack", label)

	if err := os.MkdirAll(unpacked, 0o755); err != nil {
		return "", step.fail(failf("%s cannot be made: %v", unpacked, err))
	}

	if _, err := env.must(ctx, macapp.Unpack(archive, unpacked), "%s cannot be unpacked", name); err != nil {
		return "", step.fail(err)
	}

	app := filepath.Join(unpacked, env.Settings.AppBundle())

	if info, err := os.Stat(app); err != nil || !info.IsDir() {
		return "", step.fail(failf("%s has no %s at its top", name, env.Settings.AppBundle()))
	}

	step.done("")

	step = env.begin("%s: code signature", label)

	if _, err := env.must(ctx, macapp.VerifySignature(app), "the app's code signature is not valid"); err != nil {
		return "", step.fail(err)
	}

	step.done("")

	if !full {
		return app, nil
	}

	step = env.begin("%s: team", label)
	result, err := env.run(ctx, macapp.Describe(app))

	if err != nil {
		return "", step.fail(err)
	}

	if team := macapp.TeamOf(result.Err); !result.OK() || team != env.Settings.Team {
		return "", step.fail(failf("the app is signed by team '%s', not %s", team, env.Settings.Team))
	}

	step.done(env.Settings.Team)

	step = env.begin("%s: Gatekeeper", label)

	if _, err := env.must(ctx, macapp.Gatekeeper(app), "Gatekeeper refuses the app"); err != nil {
		return "", step.fail(err)
	}

	step.done("")

	step = env.begin("%s: notarization ticket", label)

	if _, err := env.must(ctx, macapp.Ticket(app), "the app has no valid notarization ticket"); err != nil {
		return "", step.fail(err)
	}

	step.done("")

	return app, nil
}

// checkInfo is step 12: what the app says of itself.
func checkInfo(ctx context.Context, env Env, label, app, v, written, appFeed, appPublic string) (macapp.Info, error) {
	step := env.begin("%s: Info.plist", label)
	result, err := env.must(ctx, macapp.PlistXML(filepath.Join(app, "Contents", "Info.plist")), "the app's Info.plist cannot be read")

	if err != nil {
		return macapp.Info{}, step.fail(err)
	}

	info, err := macapp.ParseInfo(result.Out)

	if err != nil {
		return info, step.fail(Failure{Text: err.Error()})
	}

	switch {
	case info.ShortVersion != v:
		err = failf("the app is version %s, the tag v%s", info.ShortVersion, v)
	case !validBuild(info.Build):
		err = failf("the app's build number is not a whole number from 1: %s", info.Build)
	case info.MinimumSystem == "" || info.BundleID == "":
		err = failf("the app's Info.plist has an empty LSMinimumSystemVersion or CFBundleIdentifier")
	case info.FeedURL != appFeed && appFeed == written:
		err = failf("the app reads its updates from %s, and this writes %s: it could never be updated through this feed", info.FeedURL, written)
	case info.FeedURL != appFeed:
		err = failf("the app reads its updates from %s, and the settings expect %s (this writes %s)", info.FeedURL, appFeed, written)
	case info.PublicKey != appPublic:
		err = failf("the app's public key is %s, and %s: the app could not take an update signed with this key", info.PublicKey, expectedKey(env, appPublic))
	}

	if err != nil {
		return info, step.fail(err)
	}

	step.done(fmt.Sprintf("%s build %s, %s", info.ShortVersion, info.Build, info.BundleID))

	return info, nil
}

func expectedKey(env Env, appPublic string) string {
	if env.Settings.Trial && env.Settings.AppPublicKey != "" {
		return "the settings expect " + appPublic
	}

	if env.Settings.Trial {
		return "the key file's is " + appPublic
	}

	return "the Keychain's is " + appPublic
}

func orNone(text string) string {
	if text == "" {
		return "(none)"
	}

	return text
}

func validBuild(text string) bool {
	_, err := version.Build(text)

	return err == nil
}

// checkPair is step 13: one bundle identifier, the base feed's too, and beta newer
// than stable in version and build number alike.
func checkPair(entries []SlotEntry, before appcast.Feed) error {
	bundle := before.BundleID

	for _, entry := range entries {
		if bundle != "" && entry.BundleID != bundle {
			return failf("%s is %s, and the feed is for %s", entry.Tag, entry.BundleID, bundle)
		}

		bundle = entry.BundleID
	}

	if len(entries) == 2 {
		if err := appcast.CheckPair(&entries[0].Entry, &entries[1].Entry); err != nil {
			return Failure{Text: err.Error()}
		}
	}

	return nil
}

// writeFeed is steps 15 to 17: the feed, signed and verified, and what changes.
func writeFeed(ctx context.Context, env Env, tools sparkle.Tools, key appKey, review *Review) error {
	step := env.begin("Write the feed")
	var stable, beta *appcast.Entry
	bundle := review.Before.BundleID

	for index := range review.Entries {
		entry := &review.Entries[index]
		bundle = entry.BundleID

		if entry.Slot == "stable" {
			stable = &entry.Entry
		} else {
			beta = &entry.Entry
		}
	}

	if bundle == "" {
		return step.fail(failf("with no slot and no feed before, the feed has no bundle identifier: set a slot"))
	}

	data, err := appcast.Build(env.Settings.Repository, bundle, stable, beta, review.Before)

	if err != nil {
		return step.fail(Failure{Text: "the appcast refuses it: " + err.Error()})
	}

	review.Feed = filepath.Join(review.Work, "appcast.xml")

	if err := os.WriteFile(review.Feed, data, 0o644); err != nil {
		return step.fail(failf("the feed cannot be written: %v", err))
	}

	step.done("")

	step = env.begin("Sign the feed and verify it")

	if _, err := env.must(ctx, tools.SignFeed(key.key, review.Feed), "the feed cannot be signed"); err != nil {
		return step.fail(err)
	}

	if _, err := env.must(ctx, tools.VerifyFeed(key.key, review.Feed), "the feed's signature does not verify"); err != nil {
		return step.fail(err)
	}

	step.done("")

	step = env.begin("Compare it with gh-pages")
	var oldData []byte

	if review.Base != "" {
		data, _, err := feedBytes(ctx, env, review.Base)

		if err != nil {
			return step.fail(err)
		}

		oldData = data
	}

	signed, err := os.ReadFile(review.Feed)

	if err != nil {
		return step.fail(failf("the signed feed cannot be read: %v", err))
	}

	review.Warnings = warnings(*review)

	if bytes.Equal(signed, oldData) {
		if len(review.Pages.Behind()) > 0 {
			review.Case = Bring
		} else {
			review.Case = Nothing
		}

		step.done("the same")

		return nil
	}

	review.Diff = UnifiedDiff("gh-pages "+orNone(repo.Short8(review.Base)), "new", string(oldData), string(signed))
	review.Case = Commit
	review.Message = commitMessage(review.Before, review.Entries)
	step.done("it changes")

	return nil
}

// warnings is what the review says beside the diff.
func warnings(review Review) []string {
	var said []string
	oldStable, oldBeta, rest := review.Before.Slots()

	for _, entry := range rest {
		said = append(said, entry.Version+" is not in a slot and leaves the feed.")
	}

	for _, entry := range review.Entries {
		old := oldStable

		if entry.Slot == "beta" {
			old = oldBeta
		}

		if old != nil && old.Version == entry.Entry.Version && old.Notes != strings.TrimSpace(entry.Entry.Notes) {
			said = append(said, "The "+entry.Slot+" entry's notes were not the release's: they are now.")
		}
	}

	return said
}

// commitMessage says what changed, as the commit's message.
func commitMessage(before appcast.Feed, entries []SlotEntry) string {
	oldStable, oldBeta, _ := before.Slots()
	var newStable, newBeta *appcast.Entry

	for index := range entries {
		if entries[index].Slot == "stable" {
			newStable = &entries[index].Entry
		} else {
			newBeta = &entries[index].Entry
		}
	}

	var parts []string
	var notes []string

	changed := func(old, now *appcast.Entry) bool {
		if old == nil || now == nil {
			return old != now
		}

		copied := *now
		copied.Beta = old.Beta

		return !old.Same(copied) || old.Beta != now.Beta
	}

	if newStable != nil && changed(oldStable, newStable) {
		parts = append(parts, "Roll out Zutto "+newStable.Version)
	} else if newStable != nil && oldStable.Notes != newStable.Notes {
		notes = append(notes, newStable.Version)
	}

	if newBeta != nil && changed(oldBeta, newBeta) {
		parts = append(parts, "Roll out Zutto "+newBeta.Version+" to beta")
	} else if newBeta != nil && oldBeta.Notes != newBeta.Notes {
		notes = append(notes, newBeta.Version)
	}

	if oldBeta != nil && (newBeta == nil || newBeta.Version != oldBeta.Version) && (newStable == nil || newStable.Version != oldBeta.Version) {
		parts = append(parts, "Take Zutto "+oldBeta.Version+" out of the beta channel")
	}

	if oldStable != nil && newStable == nil {
		parts = append(parts, "Take Zutto "+oldStable.Version+" out of the appcast")
	}

	for _, v := range notes {
		parts = append(parts, "Update the notes of Zutto "+v)
	}

	if len(parts) == 0 {
		return "Write the appcast anew"
	}

	for index := 1; index < len(parts); index++ {
		parts[index] = lowerFirst(parts[index])
	}

	return strings.Join(parts, ", and ")
}

// applyPlan is the commands Publish runs.
func applyPlan(env Env, review Review) Plan {
	switch review.Case {
	case Commit:
		return Plan{
			Title: review.Message,
			Commands: []run.Command{
				repo.Commit(env.Cache, review.Message),
				repo.PushPages(env.Cache, review.OriginURL, "refs/heads/"+repo.Branch),
				repo.PushPages(env.Cache, review.GitHubURL, "refs/heads/"+repo.Branch),
			},
			Notes: []string{
				"The commit is signed: git may ask for the signing key's passphrase.",
				"Pushed to origin first; github is not tried when origin does not take it.",
			},
		}
	case Bring:
		var commands []run.Command
		var names []string

		for _, remote := range review.Pages.Behind() {
			url := review.OriginURL

			if remote == repo.GitHub {
				url = review.GitHubURL
			}

			commands = append(commands, repo.PushPages(env.Cache, url, review.Base))
			names = append(names, remote)
		}

		return Plan{
			Title:    "Bring " + strings.Join(names, " and ") + "'s gh-pages up to " + repo.Short8(review.Base),
			Commands: commands,
			Notes:    []string{"The feed is the one there already; " + strings.Join(names, " and ") + " is behind."},
		}
	}

	return Plan{Title: "Nothing to apply."}
}

// Publish commits the feed and pushes it, origin first; or brings a remote that is
// behind up. A commit that fails, or a push origin refuses, sets the cache back.
func Publish(ctx context.Context, env Env, review Review) Report {
	defer Discard(review)

	report := Report{Title: review.Plan.Title}

	switch review.Case {
	case Nothing:
		report.Done = true
		report.say("Nothing to apply.")

		return report
	case Bring:
		var pushes []push

		for index, command := range review.Plan.Commands {
			remote := review.Pages.Behind()[index]
			url := command.Argv[5]
			pushes = append(pushes, push{remote: remote, command: command, check: func(ctx context.Context) (Outcome, string) {
				return checkPages(ctx, env, url, review.Base)
			}})
		}

		outcomes, err := pushAll(ctx, env, pushes)
		report.Remotes = outcomes

		if err != nil {
			report.fail(err, Publishing, "Apply again finishes it")

			return report
		}

		report.Stage, report.Done = Published, true
		report.say("Both remotes have gh-pages %s. GitHub Pages serve it within about ten minutes.", repo.Short8(review.Base))

		return report
	}

	step := env.begin("Commit the feed to gh-pages")

	if err := stageFeed(ctx, env, review); err != nil {
		report.fail(step.fail(err), Before, "")
		report.Failure += setBack(ctx, env, review.Base)

		return report
	}

	result, err := env.run(ctx, review.Plan.Commands[0])

	if err == nil && !result.OK() {
		err = failf("the commit could not be made (can git sign?)")
	}

	if err != nil {
		report.fail(step.fail(err), Before, "")
		report.Failure += setBack(ctx, env, review.Base)

		return report
	}

	head, err := env.must(ctx, repo.Git(env.Cache, "rev-parse", "HEAD"), "the commit cannot be read")

	if err != nil {
		report.fail(step.fail(err), Publishing, "Apply again finishes it")

		return report
	}

	commit := strings.TrimSpace(head.Out)
	step.done(repo.Short8(commit))

	pushes := make([]push, 0, 2)

	for index, remote := range repo.Remotes {
		command := review.Plan.Commands[index+1]
		url := command.Argv[5]
		pushes = append(pushes, push{remote: remote, command: command, check: func(ctx context.Context) (Outcome, string) {
			return checkPages(ctx, env, url, commit)
		}})
	}

	outcomes, err := pushAll(ctx, env, pushes)
	report.Remotes = outcomes

	if err != nil {
		if report.fail(err, Publishing, "Apply again finishes it"); report.Interrupted {
			return report
		}

		switch {
		case outcomes[0].Outcome == DoesNotHaveIt:
			report.Stage = Before
			report.Failure = strings.TrimRight(report.Failure, ".") + ": nothing was published" + setBack(ctx, env, review.Base)
		case outcomes[0].Outcome == NotKnown:
			report.Failure = strings.TrimRight(report.Failure, ".") + ". Whether origin has it is not known: refresh (r) and look at the gh-pages line"
		default:
			report.Failure = strings.TrimRight(report.Failure, ".") + ". Not published yet: origin has the commit and github does not. Apply again pushes it to github."
		}

		return report
	}

	report.Stage, report.Done = Published, true
	report.say("%s (%s), on both remotes.", review.Message, repo.Short8(commit))
	report.say("GitHub Pages serve it within about ten minutes.")

	return report
}

// stageFeed copies the signed feed into the cache, with .nojekyll, and stages both.
func stageFeed(ctx context.Context, env Env, review Review) error {
	data, err := os.ReadFile(review.Feed)

	if err != nil {
		return failf("the signed feed cannot be read: %v", err)
	}

	if err := os.WriteFile(filepath.Join(env.Cache, "appcast.xml"), data, 0o644); err != nil {
		return failf("the feed cannot be copied into the cache: %v", err)
	}

	nojekyll := filepath.Join(env.Cache, ".nojekyll")

	if _, err := os.Stat(nojekyll); err != nil {
		if err := os.WriteFile(nojekyll, nil, 0o644); err != nil {
			return failf(".nojekyll cannot be made: %v", err)
		}
	}

	_, err = env.must(ctx, repo.Git(env.Cache, "add", "appcast.xml", ".nojekyll"), "the change could not be staged")

	return err
}

// setBack sets the cache back to the base after a commit or a push that failed.
func setBack(ctx context.Context, env Env, base string) string {
	ctx = context.WithoutCancel(ctx)

	if base == "" {
		if err := os.RemoveAll(env.Cache); err != nil {
			return "; the cache could not be emptied, and the next Apply does it"
		}

		if ensureCache(ctx, env) != nil {
			return "; the cache could not be made again, and the next Apply does it"
		}

		return ", and the cache is as before"
	}

	for _, command := range repo.ResetCache(env.Cache, base) {
		if result := env.Runner.Run(ctx, command); !result.OK() {
			return "; the cache could not be set back, and the next Apply does it"
		}
	}

	return ", and the cache is as before"
}

// checkPages asks a remote whether its gh-pages is a commit.
func checkPages(ctx context.Context, env Env, url, commit string) (Outcome, string) {
	result, err := env.run(ctx, repo.Git(env.Cache, "ls-remote", url, "refs/heads/"+repo.Branch))

	if err != nil || !result.OK() {
		return NotKnown, result.FirstLine()
	}

	refs := repo.ParseLsRemote(result.Out)

	if refs.Heads[repo.Branch] == commit {
		return HasIt, ""
	}

	return DoesNotHaveIt, ""
}

// Discard removes the review's work folder.
func Discard(review Review) {
	if review.Work != "" {
		os.RemoveAll(review.Work)
	}
}
