package ops

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

// testFolder is a folder with the two archives a Debug build would update between,
// and the world answering for a test feed: the app reads the folder's feed with the
// key file's key.
func testFolder(t *testing.T, w *world) (string, TestFeedOptions) {
	t.Helper()

	w.trial()
	folder := filepath.Join(w.dir, "feed")
	os.MkdirAll(folder, 0o755)

	for _, v := range []string{"0.1.2", "0.1.3"} {
		os.WriteFile(filepath.Join(folder, "Zutto-"+v+".zip"), []byte("zip "+v), 0o644)
	}

	os.WriteFile(filepath.Join(folder, "Zutto-0.1.3.md"), []byte("Beta notes.\n"), 0o644)

	key, _ := os.ReadFile(w.env.Settings.KeyFile)
	public := mustPublic(t, string(key))
	w.plists["0.1.2"] = strings.Replace(plist("0.1.2", "4", "http://127.0.0.1:8377/appcast.xml", public), "com.secfolder.Zutto", "com.secfolder.Zutto.debug", 1)
	w.plists["0.1.3"] = strings.Replace(plist("0.1.3", "7", "http://127.0.0.1:8377/appcast.xml", public), "com.secfolder.Zutto", "com.secfolder.Zutto.debug", 1)
	w.env.Settings.Repository = "gritse/zutto"

	return folder, TestFeedOptions{Folder: folder, KeyFile: w.env.Settings.KeyFile, Stable: "0.1.2", Beta: "0.1.3"}
}

func mustPublic(t *testing.T, seed string) string {
	t.Helper()

	public, err := publicOfSeed(seed)

	if err != nil {
		t.Fatal(err)
	}

	return public
}

func TestTestFeedWritesTheFoldersFeedWithTheKeyFileAndRunsNeitherGhNorGit(t *testing.T) {
	w := newWorld(t)
	folder, options := testFolder(t, w)
	result, err := TestFeed(w.ctx(), w.env, options)

	if err != nil {
		t.Fatalf("%v\n%v", err, strs(w.f.Calls()))
	}

	data, _ := os.ReadFile(filepath.Join(folder, "appcast.xml"))
	feed := string(data)

	if !result.Written || !strings.Contains(feed, `url="http://127.0.0.1:8377/Zutto-0.1.3.zip"`) || !strings.Contains(feed, "Beta notes.") ||
		!strings.Contains(feed, "com.secfolder.Zutto.debug") || !strings.Contains(result.Diff, "+++ new") {
		t.Fatalf("%+v\n%s", result, feed)
	}

	for _, command := range w.f.Calls() {
		if name := filepath.Base(command.Argv[0]); name == "gh" || name == "git" || name == "spctl" || name == "xcrun" {
			t.Errorf("test-feed ran %s", command)
		}

		if name := filepath.Base(command.Argv[0]); name == "sign_update" && arg(command, "--ed-key-file") != options.KeyFile {
			t.Errorf("signed without the key file: %s", command)
		}
	}

	again, err := TestFeed(w.ctx(), w.env, options)

	if err != nil || !again.Same {
		t.Fatalf("%+v %v", again, err)
	}
}

func TestTestFeedRefusesAReleaseBuild(t *testing.T) {
	w := newWorld(t)
	_, options := testFolder(t, w)
	w.plists["0.1.3"] = plist("0.1.3", "7", "https://gritse.github.io/zutto/appcast.xml", keychain)

	_, err := TestFeed(w.ctx(), w.env, options)

	if err == nil || !strings.Contains(err.Error(), "the app reads its updates from https://gritse.github.io/zutto/appcast.xml, and this writes http://127.0.0.1:8377/appcast.xml") {
		t.Fatal(err)
	}
}

func TestTestFeedChecksTheAppsKeyAgainstTheKeyFile(t *testing.T) {
	w := newWorld(t)
	_, options := testFolder(t, w)
	w.plists["0.1.3"] = plist("0.1.3", "7", "http://127.0.0.1:8377/appcast.xml", keychain)

	if _, err := TestFeed(w.ctx(), w.env, options); err == nil || !strings.Contains(err.Error(), "the app's public key is "+keychain) {
		t.Fatal(err)
	}
}

func TestTestFeedWithoutTheZipSaysSo(t *testing.T) {
	w := newWorld(t)
	folder, options := testFolder(t, w)
	os.Remove(filepath.Join(folder, "Zutto-0.1.3.zip"))

	if _, err := TestFeed(w.ctx(), w.env, options); err == nil || !strings.Contains(err.Error(), "no Zutto-0.1.3.zip in "+folder) {
		t.Fatal(err)
	}
}

func TestTestFeedChecksTheCodeSignature(t *testing.T) {
	w := newWorld(t)
	_, options := testFolder(t, w)
	w.f.Fail("codesign --verify", "invalid signature")

	if _, err := TestFeed(w.ctx(), w.env, options); err == nil || !strings.Contains(err.Error(), "code signature is not valid") {
		t.Fatal(err)
	}

	if len(w.f.Called("sign_update")) != 0 {
		t.Fatal("signed")
	}
}

func TestTestFeedTakesAnotherBase(t *testing.T) {
	w := newWorld(t)
	folder, options := testFolder(t, w)
	options.Base = "http://127.0.0.1:9000/"
	options.Beta = ""
	w.plists["0.1.2"] = strings.Replace(w.plists["0.1.2"], "http://127.0.0.1:8377/appcast.xml", "http://127.0.0.1:9000/appcast.xml", 1)

	if _, err := TestFeed(w.ctx(), w.env, options); err != nil {
		t.Fatal(err)
	}

	data, _ := os.ReadFile(filepath.Join(folder, "appcast.xml"))
	contains(t, string(data), `url="http://127.0.0.1:9000/Zutto-0.1.2.zip"`)
}

func TestTestFeedDryRunWritesNothing(t *testing.T) {
	w := newWorld(t)
	folder, options := testFolder(t, w)
	w.env.DryRun = true
	result, err := TestFeed(w.ctx(), w.env, options)

	if err != nil || result.Written || result.Diff == "" {
		t.Fatal(result, err)
	}

	if _, err := os.Stat(filepath.Join(folder, "appcast.xml")); !os.IsNotExist(err) {
		t.Fatal("a dry run wrote the feed")
	}
}

func TestTestFeedNeedsAKeyFileAndASlot(t *testing.T) {
	w := newWorld(t)
	_, options := testFolder(t, w)

	noKey := options
	noKey.KeyFile = ""

	if _, err := TestFeed(w.ctx(), w.env, noKey); err == nil || !strings.Contains(err.Error(), "--key-file") {
		t.Fatal(err)
	}

	noSlot := options
	noSlot.Stable, noSlot.Beta = "", ""

	if _, err := TestFeed(w.ctx(), w.env, noSlot); err == nil || !strings.Contains(err.Error(), "name the slots") {
		t.Fatal(err)
	}

	missing := options
	missing.Folder = filepath.Join(w.dir, "none")

	if _, err := TestFeed(w.ctx(), w.env, missing); err == nil || !strings.Contains(err.Error(), "no folder at") {
		t.Fatal(err)
	}

}
