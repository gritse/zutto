package ops

import (
	"context"
	"os"
	"path/filepath"
	"reflect"
	"strings"
	"testing"

	"github.com/gritse/zutto/Tools/release/internal/run"
	"github.com/gritse/zutto/Tools/release/internal/settings"
)

// promoted is the world after v0.1.3 was promoted, with v0.1.4 a prerelease.
func (w *world) promoted() {
	w.releases = `[{"tagName":"v0.1.4","name":"Zutto 0.1.4","isDraft":false,"isPrerelease":true,"isLatest":false},
		{"tagName":"v0.1.3","name":"Zutto 0.1.3","isDraft":false,"isPrerelease":false,"isLatest":true},
		{"tagName":"v0.1.2","name":"Zutto 0.1.2","isDraft":false,"isPrerelease":false,"isLatest":false}]`
	w.bodies["v0.1.4"] = "Beta things.\n\nBuilt from x by [this run](u).\n"
	w.plists["0.1.4"] = plist("0.1.4", "8", settings.ZuttoFeed, keychain)
}

func prepare(t *testing.T, w *world, stable, beta string) Review {
	t.Helper()

	review, err := Prepare(w.ctx(), w.env, stable, beta)

	if err != nil {
		t.Fatalf("%v\n%v", err, strs(w.f.Calls()))
	}

	return review
}

func TestBetaIsAddedAndStableIsUntouched(t *testing.T) {
	w := newWorld(t)
	review := prepare(t, w, "v0.1.2", "v0.1.3")

	if review.Case != Commit || review.Message != "Roll out Zutto 0.1.3 to beta" || review.Base != pagesA {
		t.Fatalf("%+v", review)
	}

	data, _ := os.ReadFile(review.Feed)
	feed := string(data)

	contains(t, feed, "<sparkle:channel>beta</sparkle:channel>")
	contains(t, feed, "Wed, 16 Dec 2026 18:07:32 +0000") // 0.1.2 keeps its date
	contains(t, feed, `url="https://github.com/gritse/zutto/releases/download/v0.1.3/Zutto-0.1.3.zip" sparkle:edSignature="SIG-Zutto-0.1.3.zip" length="13"`)
	contains(t, review.Diff, "+      <sparkle:channel>beta</sparkle:channel>")
	contains(t, strings.Join(review.Plan.Notes, " "), "signed")

	want := []string{
		"git -C " + w.env.Cache + " commit --quiet -S -m 'Roll out Zutto 0.1.3 to beta'",
		"git -C " + w.env.Cache + " push --quiet https://example.com/zutto.git refs/heads/gh-pages:refs/heads/gh-pages",
		"git -C " + w.env.Cache + " push --quiet https://github.com/gritse/zutto.git refs/heads/gh-pages:refs/heads/gh-pages",
	}

	if !reflect.DeepEqual(strs(review.Plan.Commands), want) {
		t.Fatal(strs(review.Plan.Commands))
	}

	if len(w.writes()) != 0 {
		t.Fatal("Prepare wrote", w.writes())
	}
}

func TestTheChecksComeBeforeAnythingIsSignedForBothSlots(t *testing.T) {
	w := newWorld(t)
	w.promoted()
	prepare(t, w, "v0.1.3", "v0.1.4")

	firstSignature := w.f.Index("sign_update")
	lastCheck := w.f.LastIndex("plutil")

	if firstSignature < 0 || lastCheck < 0 || firstSignature < lastCheck {
		t.Fatalf("signed at %d, last check at %d: %v", firstSignature, lastCheck, strs(w.f.Calls()))
	}

	for _, pattern := range []string{"gh attestation verify", "codesign --verify", "codesign -dv", "spctl", "xcrun stapler", "gh release download"} {
		if got := len(w.f.Called(pattern)); got != 2 {
			t.Errorf("%s ran %d times", pattern, got)
		}

		if w.f.LastIndex(pattern) > firstSignature {
			t.Errorf("%s ran after a signature", pattern)
		}
	}
}

func TestNothingIsSignedWhenAnyCheckFails(t *testing.T) {
	cases := []struct {
		name string
		set  func(w *world)
		says string
	}{
		{"4 a draft", func(w *world) {
			w.releases = strings.Replace(w.releases, `"isDraft":false,"isPrerelease":true`, `"isDraft":true,"isPrerelease":true`, 1)
		}, "v0.1.4 is a draft"},
		{"4 no zip", func(w *world) {
			w.f.Prepend("gh release view v0.1.4", ok(`{"tagName":"v0.1.4","isDraft":false,"isPrerelease":true,"body":"","assets":[{"name":"SHA256SUMS"}]}`))
		}, "the release v0.1.4 has no Zutto-0.1.4.zip"},
		{"5 download", func(w *world) { w.f.Fail("gh release download v0.1.4", "HTTP 404") }, "Zutto-0.1.4.zip cannot be downloaded from the release v0.1.4: HTTP 404"},
		{"6 attestation", func(w *world) { w.f.Fail("gh attestation verify", "✗ Verification failed") }, "has no attestation that release.yml built it from v0.1.3"},
		{"7 unpack", func(w *world) { w.f.Fail("ditto", "ditto: Couldn't read PKZip signature") }, "cannot be unpacked"},
		{"7 no app", func(w *world) { w.f.Prepend("ditto", ok("")) }, "has no Zutto.app at its top"},
		{"8 signature", func(w *world) { w.f.Fail("codesign --verify", "a sealed resource is missing or invalid") }, "the app's code signature is not valid: a sealed resource is missing or invalid"},
		{"9 team", func(w *world) { w.f.Prepend("codesign -dv", run.Result{Err: "TeamIdentifier=not set\n"}) }, "the app is signed by team '', not 2QN8MRJ9Q8"},
		{"10 Gatekeeper", func(w *world) { w.f.Fail("spctl", "rejected") }, "Gatekeeper refuses the app: rejected"},
		{"11 ticket", func(w *world) { w.f.Fail("xcrun stapler", "does not have a ticket stapled") }, "no valid notarization ticket"},
		{"12 version", func(w *world) { w.plists["0.1.4"] = plist("0.1.5", "8", settings.ZuttoFeed, keychain) }, "the app is version 0.1.5, the tag v0.1.4"},
		{"12 build", func(w *world) { w.plists["0.1.4"] = plist("0.1.4", "8a", settings.ZuttoFeed, keychain) }, "build number is not a whole number from 1: 8a"},
		{"12 feed", func(w *world) { w.plists["0.1.4"] = plist("0.1.4", "8", "http://127.0.0.1:8377/appcast.xml", keychain) }, "the app reads its updates from http://127.0.0.1:8377/appcast.xml, and this writes https://gritse.github.io/zutto/appcast.xml"},
		{"12 key", func(w *world) { w.plists["0.1.4"] = plist("0.1.4", "8", settings.ZuttoFeed, "OTHER=") }, "the app's public key is OTHER=, and the Keychain's is " + keychain},
		{"12 missing key", func(w *world) {
			w.plists["0.1.4"] = strings.Replace(plist("0.1.4", "8", settings.ZuttoFeed, keychain), "SUPublicEDKey", "X", 1)
		}, "the app's Info.plist has no SUPublicEDKey"},
		{"13 build order", func(w *world) { w.plists["0.1.4"] = plist("0.1.4", "7", settings.ZuttoFeed, keychain) }, "beta, 0.1.4 (build 7), has the version or the build number of stable, 0.1.3 (build 7)"},
		{"13 build lower", func(w *world) { w.plists["0.1.4"] = plist("0.1.4", "5", settings.ZuttoFeed, keychain) }, "out of order with stable, 0.1.3 (build 7)"},
		{"13 bundle", func(w *world) {
			w.plists["0.1.4"] = strings.Replace(plist("0.1.4", "8", settings.ZuttoFeed, keychain), "com.secfolder.Zutto", "com.secfolder.Zutto.debug", 1)
		}, "v0.1.4 is com.secfolder.Zutto.debug, and the feed is for com.secfolder.Zutto"},
	}

	for _, c := range cases {
		w := newWorld(t)
		w.promoted()
		c.set(w)
		_, err := Prepare(w.ctx(), w.env, "v0.1.3", "v0.1.4")

		if err == nil || !strings.Contains(err.Error(), c.says) {
			t.Errorf("%s: %v", c.name, err)
		}

		if signed := w.f.Called("sign_update"); len(signed) != 0 {
			t.Errorf("%s: signed %v", c.name, strs(signed))
		}

		if len(w.writes()) != 0 {
			t.Errorf("%s: wrote %v", c.name, w.writes())
		}
	}
}

func TestStableRefusesAPrerelease(t *testing.T) {
	w := newWorld(t)
	_, err := Prepare(w.ctx(), w.env, "v0.1.3", "")

	if err == nil || !strings.Contains(err.Error(), "v0.1.3 is a prerelease: stable takes a full release") {
		t.Fatal(err)
	}
}

func TestAReleaseIsSignedWithTheKeychainsKey(t *testing.T) {
	w := newWorld(t)
	prepare(t, w, "v0.1.2", "v0.1.3")

	for _, command := range w.f.Called("sign_update") {
		if arg(command, "--account") != "zutto" || arg(command, "--ed-key-file") != "" {
			t.Fatal(command.Argv)
		}
	}

	if len(w.f.Called("generate_keys --account zutto -p")) != 1 {
		t.Fatal("the Keychain's public key was not read")
	}
}

func TestATrialIsSignedWithTheKeyFileAndNeverTheKeychain(t *testing.T) {
	w := newWorld(t)
	w.trial()
	review := prepare(t, w, "v0.1.2", "v0.1.3")

	for _, command := range w.f.Called("sign_update") {
		if arg(command, "--ed-key-file") != w.env.Settings.KeyFile || arg(command, "--account") != "" {
			t.Fatal(command.Argv)
		}
	}

	if len(w.f.Called("generate_keys")) != 0 {
		t.Fatal("a trial read the Keychain")
	}

	if strs(w.f.Called("gh attestation verify"))[0] != "gh attestation verify "+review.Entries[0].Archive+" --repo example/zutto-trial --signer-workflow example/zutto-trial/.github/workflows/release.yml --source-ref refs/tags/v0.1.2" {
		t.Fatal(strs(w.f.Called("gh attestation verify")))
	}

	data, _ := os.ReadFile(review.Feed)
	contains(t, string(data), "https://github.com/example/zutto-trial/releases/download/v0.1.3/Zutto-0.1.3.zip")
}

func TestATrialChecksWhatTheSettingsExpectExactly(t *testing.T) {
	w := newWorld(t)
	w.trial()
	w.env.Settings.AppFeed = w.env.Settings.Feed
	_, err := Prepare(w.ctx(), w.env, "v0.1.2", "")

	if err == nil || !strings.Contains(err.Error(), "the app reads its updates from https://gritse.github.io/zutto/appcast.xml, and this writes https://example.github.io/zutto-trial/appcast.xml") {
		t.Fatal(err)
	}

	w = newWorld(t)
	w.trial()
	w.env.Settings.AppPublicKey = ""
	_, err = Prepare(w.ctx(), w.env, "v0.1.2", "")

	if err == nil || !strings.Contains(err.Error(), "the app's public key is "+keychain+", and the key file's is") {
		t.Fatal(err)
	}
}

func TestTheCacheIsSetToTheBase(t *testing.T) {
	w := newWorld(t)
	prepare(t, w, "v0.1.2", "v0.1.3")

	checkout := w.f.Called("git checkout")

	if len(checkout) != 1 || strs(checkout)[0] != "git -C "+w.env.Cache+" checkout --quiet --force -B gh-pages "+pagesA || len(w.f.Called("git clean -fdx")) != 1 {
		t.Fatal(strs(w.f.Calls()))
	}
}

func TestTheFirstApplyStartsGhPages(t *testing.T) {
	w := newWorld(t)
	delete(w.origin, "refs/heads/gh-pages")
	delete(w.github, "refs/heads/gh-pages")
	os.MkdirAll(filepath.Join(w.env.Cache, "stray"), 0o755)
	review := prepare(t, w, "", "v0.1.3")

	if review.Base != "" || review.Case != Commit || len(w.f.Called("git checkout")) != 0 || len(w.f.Called("git init")) != 2 {
		t.Fatalf("%+v %v", review, strs(w.f.Calls()))
	}

	if _, err := os.Stat(filepath.Join(w.env.Cache, "stray")); !os.IsNotExist(err) {
		t.Fatal("the cache was not made anew")
	}

	contains(t, review.Diff, "--- gh-pages (none)")
}

func TestDivergedGhPagesRefuseAndNameBothCommits(t *testing.T) {
	w := newWorld(t)
	w.github["refs/heads/gh-pages"] = pagesB
	_, err := Prepare(w.ctx(), w.env, "v0.1.2", "")

	if err == nil || !strings.Contains(err.Error(), "origin's gh-pages (aaaaaaa) and github's (bbbbbbb) diverged") {
		t.Fatal(err)
	}
}

func TestTheSameFeedTwiceIsNothingToApply(t *testing.T) {
	w := newWorld(t)
	review := prepare(t, w, "v0.1.2", "v0.1.3")
	data, _ := os.ReadFile(review.Feed)
	w.feeds[pagesA] = string(data)

	again := prepare(t, w, "v0.1.2", "v0.1.3")

	if again.Case != Nothing || len(again.Plan.Commands) != 0 || again.Plan.Title != "Nothing to apply." {
		t.Fatalf("%+v", again)
	}

	if report := Publish(w.ctx(), w.env, again); !report.Done || len(w.writes()) != 0 {
		t.Fatalf("%+v", report)
	}
}

func TestARemoteBehindIsPushedWithoutACommit(t *testing.T) {
	w := newWorld(t)
	review := prepare(t, w, "v0.1.2", "v0.1.3")
	data, _ := os.ReadFile(review.Feed)
	w.feeds[pagesB] = string(data)
	w.github["refs/heads/gh-pages"] = pagesB
	w.f.Prepend("git merge-base --is-ancestor "+pagesA+" "+pagesB, ok(""))

	again := prepare(t, w, "v0.1.2", "v0.1.3")

	if again.Case != Bring || again.Base != pagesB {
		t.Fatalf("%+v", again)
	}

	want := []string{"git -C " + w.env.Cache + " push --quiet https://example.com/zutto.git " + pagesB + ":refs/heads/gh-pages"}

	if !reflect.DeepEqual(strs(again.Plan.Commands), want) {
		t.Fatal(strs(again.Plan.Commands))
	}

	report := Publish(w.ctx(), w.env, again)

	if !report.Done || !reflect.DeepEqual(w.writes(), want) || len(w.f.Called("git commit")) != 0 {
		t.Fatalf("%+v %v", report, w.writes())
	}
}

func publish(t *testing.T, w *world, stable, beta string) (Review, Report) {
	t.Helper()

	review := prepare(t, w, stable, beta)

	return review, Publish(w.ctx(), w.env, review)
}

func TestApplyCommitsAndPushesToOriginThenGitHub(t *testing.T) {
	w := newWorld(t)
	review := prepare(t, w, "v0.1.2", "v0.1.3")
	signed, _ := os.ReadFile(review.Feed)
	report := Publish(w.ctx(), w.env, review)

	if !report.Done || report.Stage != Published || !reflect.DeepEqual(outcomes(report), []Outcome{HasIt, HasIt}) {
		t.Fatalf("%+v", report)
	}

	if !reflect.DeepEqual(w.writes(), strs(review.Plan.Commands)) {
		t.Fatalf("%v\n%v", w.writes(), strs(review.Plan.Commands))
	}

	contains(t, report.Text(), "GitHub Pages serve it within about ten minutes.")

	data, _ := os.ReadFile(filepath.Join(w.env.Cache, "appcast.xml"))

	if len(data) == 0 || string(data) != string(signed) {
		t.Fatal("the cache's feed is not the signed one")
	}

	if _, err := os.Stat(filepath.Join(w.env.Cache, ".nojekyll")); err != nil {
		t.Fatal(".nojekyll was not made")
	}

	if _, err := os.Stat(review.Work); !os.IsNotExist(err) {
		t.Fatal("the work folder stays")
	}
}

func TestACommitThatFailsSetsTheCacheBackAndPublishesNothing(t *testing.T) {
	w := newWorld(t)
	w.f.Fail("git commit", "error: gpg failed to sign the data")
	_, report := publish(t, w, "v0.1.2", "v0.1.3")

	if report.Done || report.Stage != Before || len(w.f.Called("git push")) != 0 {
		t.Fatalf("%+v", report)
	}

	contains(t, report.Failure, "can git sign?")

	if reset := strs(w.f.Called("git reset")); len(reset) != 1 || reset[0] != "git -C "+w.env.Cache+" reset --quiet --hard "+pagesA {
		t.Fatal(reset)
	}
}

func TestAPushRefusedByOriginLeavesGitHubNotTriedAndTheCacheSetBack(t *testing.T) {
	w := newWorld(t)
	w.f.Fail("git push https://example.com/zutto.git", "remote: rejected")
	_, report := publish(t, w, "v0.1.2", "v0.1.3")

	if !reflect.DeepEqual(outcomes(report), []Outcome{DoesNotHaveIt, NotTried}) || report.Stage != Before || len(w.f.Called("git push https://github.com/gritse/zutto.git")) != 0 {
		t.Fatalf("%+v", report)
	}

	contains(t, report.Failure, "nothing was published")

	if len(w.f.Called("git reset --hard")) != 1 {
		t.Fatal("the cache was not set back")
	}
}

func TestAPushRefusedByGitHubAfterOriginIsNotPublishedYet(t *testing.T) {
	w := newWorld(t)
	w.f.Fail("git push https://github.com/gritse/zutto.git", "fatal: Authentication failed")
	_, report := publish(t, w, "v0.1.2", "v0.1.3")

	if !reflect.DeepEqual(outcomes(report), []Outcome{HasIt, DoesNotHaveIt}) || report.Stage != Publishing {
		t.Fatalf("%+v", report)
	}

	contains(t, report.Failure, "Not published yet: origin has the commit and github does not. Apply again pushes it to github.")

	if len(w.f.Called("git reset")) != 0 {
		t.Fatal("the cache was set back though origin has the commit")
	}
}

func TestAPagesPushThatFailedButLandedIsPublished(t *testing.T) {
	w := newWorld(t)
	w.f.Fail("git push https://github.com/gritse/zutto.git", "error: RPC failed")
	w.f.Prepend("git ls-remote https://github.com/gritse/zutto.git refs/heads/gh-pages", ok(newPages+"\trefs/heads/gh-pages\n"))
	_, report := publish(t, w, "v0.1.2", "v0.1.3")

	if !report.Done || !reflect.DeepEqual(outcomes(report), []Outcome{HasIt, HasIt}) {
		t.Fatalf("%+v", report)
	}
}

func TestAPagesPushWhenOriginCannotBeAsked(t *testing.T) {
	w := newWorld(t)
	w.f.Fail("git push https://example.com/zutto.git", "Connection reset")
	w.f.Fail("git ls-remote https://example.com/zutto.git refs/heads/gh-pages", "Connection refused")
	_, report := publish(t, w, "v0.1.2", "v0.1.3")

	if !reflect.DeepEqual(outcomes(report), []Outcome{NotKnown, NotTried}) {
		t.Fatalf("%+v", report)
	}

	contains(t, report.Failure, "Whether origin has it is not known")
}

func TestAnInterruptBeforeTheCommitPublishesNothing(t *testing.T) {
	w := newWorld(t)
	ctx, cancel := context.WithCancel(context.Background())
	w.f.CancelAt, w.f.Cancel = "gh attestation verify", cancel
	_, err := Prepare(ctx, w.env, "v0.1.2", "v0.1.3")

	if !Interrupted(err) || len(w.f.Called("sign_update")) != 0 {
		t.Fatal(err)
	}
}

func TestAnInterruptDuringThePagesPush(t *testing.T) {
	w := newWorld(t)
	review := prepare(t, w, "v0.1.2", "v0.1.3")
	ctx, cancel := context.WithCancel(context.Background())
	w.f.CancelAt, w.f.Cancel = "git push https://github.com/gritse/zutto.git", cancel
	report := Publish(ctx, w.env, review)

	if !report.Interrupted || report.Stage != Publishing || !reflect.DeepEqual(outcomes(report), []Outcome{HasIt, NotKnown}) {
		t.Fatalf("%+v", report)
	}

	contains(t, report.Failure, "the push may have gone through")
}

func TestCommitMessages(t *testing.T) {
	w := newWorld(t)
	w.promoted()

	// Today: stable 0.1.2. Stable 0.1.3 and beta 0.1.4.
	if review := prepare(t, w, "v0.1.3", "v0.1.4"); review.Message != "Roll out Zutto 0.1.3, and roll out Zutto 0.1.4 to beta" {
		t.Fatal(review.Message)
	}

	// With beta 0.1.3 published, stable 0.1.3: the beta is promoted.
	w.feeds[pagesA] = strings.Replace(feed012(), "</item>", "</item>\n<item><sparkle:version>7</sparkle:version><sparkle:shortVersionString>0.1.3</sparkle:shortVersionString><sparkle:channel>beta</sparkle:channel><sparkle:minimumSystemVersion>27.0</sparkle:minimumSystemVersion><pubDate>d</pubDate><enclosure url=\"u\" sparkle:edSignature=\"s\" length=\"1\"/></item>", 1)

	if review := prepare(t, w, "v0.1.3", ""); review.Message != "Roll out Zutto 0.1.3" {
		t.Fatal(review.Message)
	}

	if review := prepare(t, w, "v0.1.2", ""); review.Message != "Take Zutto 0.1.3 out of the beta channel" {
		t.Fatal(review.Message)
	}

	if review := prepare(t, w, "", ""); review.Message != "Take Zutto 0.1.3 out of the beta channel, and take Zutto 0.1.2 out of the appcast" {
		t.Fatal(review.Message)
	}

	w.bodies["v0.1.2"] = "New notes.\n\nBuilt from abc\n"
	w.feeds[pagesA] = feed012()

	if review := prepare(t, w, "v0.1.2", ""); review.Message != "Update the notes of Zutto 0.1.2" || !strings.Contains(strings.Join(review.Warnings, " "), "notes were not the release's") {
		t.Fatal(review.Message, review.Warnings)
	}
}

func TestEntriesOutsideTheSlotsLeaveAndAreSaid(t *testing.T) {
	w := newWorld(t)
	w.feeds[pagesA] = strings.Replace(feed012(), "</item>", "</item>\n<item><sparkle:version>3</sparkle:version><sparkle:shortVersionString>0.1.1</sparkle:shortVersionString><sparkle:minimumSystemVersion>27.0</sparkle:minimumSystemVersion><pubDate>d</pubDate><enclosure url=\"u\" sparkle:edSignature=\"s\" length=\"1\"/></item>", 1)
	review := prepare(t, w, "v0.1.2", "")

	contains(t, strings.Join(review.Warnings, " "), "0.1.1 is not in a slot and leaves the feed.")
}

func TestADryRunWritesNothingInAnyAction(t *testing.T) {
	w := newWorld(t)
	w.promoted()
	w.newTagOnGitHub()
	w.version = "0.1.5"
	w.env.DryRun = true
	readOnly := w.env
	readOnly.Runner = run.ReadOnly{Inner: w.f}
	w.editor([]byte("New.\n"))
	w.env.Getenv = func(name string) string { return map[string]string{"EDITOR": "code"}[name] }
	readOnly.Getenv = w.env.Getenv

	PlanNewTag(w.ctx(), readOnly)
	PlanPushTag(w.ctx(), readOnly, "v0.1.4")
	PlanRunWorkflow(w.ctx(), readOnly, "v0.1.4")
	PlanPromote(w.ctx(), readOnly, "v0.1.4")
	PlanMakeLatest(w.ctx(), readOnly, "v0.1.2")
	PlanNotes(w.ctx(), readOnly, "v0.1.3")
	PlanDeleteTag(w.ctx(), readOnly, "v0.1.4")
	review, _ := Prepare(w.ctx(), readOnly, "v0.1.3", "v0.1.4")
	Discard(review)

	// The names of the commands that write, as rollout_test.py's WRITES was.
	writing := []string{"git tag", "git push", "git commit", "gh workflow run", "gh release edit"}

	for _, command := range w.f.Calls() {
		for _, pattern := range writing {
			if strings.Join(strings.Fields(pattern), " ") == command.Name() || (command.Name() == "gh release edit" && pattern == "gh release edit") {
				t.Errorf("a dry run ran %s", command)
			}
		}

		if command.Writes {
			t.Errorf("a command that writes reached the runner: %s", command)
		}
	}

	// ReadOnly is the second lock: a Do… a bug would call is refused.
	_, tag, err := PlanNewTag(w.ctx(), w.env)

	if err != nil {
		t.Fatal(err)
	}

	before := len(w.f.Calls())
	DoNewTag(w.ctx(), readOnly, tag)

	for _, command := range w.f.Calls()[before:] {
		if command.Writes {
			t.Errorf("ReadOnly passed %s", command)
		}
	}
}

func TestEveryCommandThatWritesIsMarked(t *testing.T) {
	w := newWorld(t)
	w.pushed()
	_, report := newTag(t, w)

	if !report.Done {
		t.Fatal(report)
	}

	w2 := newWorld(t)
	publish(t, w2, "v0.1.2", "v0.1.3")

	for _, world := range []*world{w, w2} {
		for _, command := range world.f.Calls() {
			name := command.Name()
			writes := name == "git tag" || name == "git push" || name == "git commit" || name == "gh workflow run" || name == "gh release edit"

			if writes != command.Writes {
				t.Errorf("%s: Writes is %v", command, command.Writes)
			}
		}
	}
}
