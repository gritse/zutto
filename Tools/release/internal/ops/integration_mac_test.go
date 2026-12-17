//go:build integration

package ops_test

// What only the real Mac tools and Sparkle's real sign_update can prove. These run
// with ZUTTO_RELEASE_MAC=1 alone.

import (
	"bytes"
	"context"
	"errors"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/gritse/zutto/Tools/release/internal/appcast"
	"github.com/gritse/zutto/Tools/release/internal/ops"
	"github.com/gritse/zutto/Tools/release/internal/run"
)

func onMac(t *testing.T) {
	if !mac() {
		t.Skip("needs ZUTTO_RELEASE_MAC=1 and the real tools")
	}
}

// changedZip unpacks the real archive of a version, changes its app, packs it again
// as the release's archive, and makes the played gh hand that one out.
func (w *world) changedZip(version string, change func(app string)) {
	w.t.Helper()

	folder := filepath.Join(w.p.Dir, "changed")
	os.MkdirAll(filepath.Join(folder, "zips"), 0o755)
	name := "Zutto-" + version + ".zip"

	if _, err := w.p.Run(folder, "ditto", "-x", "-k", filepath.Join(w.p.Zips, name), filepath.Join(folder, "app")); err != nil {
		w.t.Fatal(err)
	}

	app := filepath.Join(folder, "app", "Zutto.app")
	change(app)

	if _, err := w.p.Run(folder, "ditto", "-c", "-k", "--keepParent", app, filepath.Join(folder, "zips", name)); err != nil {
		w.t.Fatal(err)
	}

	w.p.SetState(func(state map[string]any) { state["zips"] = filepath.Join(folder, "zips") })
}

func (w *world) released(version string) {
	w.t.Helper()

	if report := w.tag(); !report.Done {
		w.t.Fatalf("%+v", report)
	}

	w.single(ops.PlanRunWorkflow, "v"+version)
}

func TestAChangedByteInsideTheAppFailsTheCodeSignature(t *testing.T) {
	onMac(t)

	w := newWorld(t, "0.1.2")
	w.released("0.1.2")
	w.changedZip("0.1.2", func(app string) {
		matches, _ := filepath.Glob(filepath.Join(app, "Contents", "Resources", "*.icns"))

		if len(matches) == 0 {
			t.Fatal("no resource to change")
		}

		data, _ := os.ReadFile(matches[0])
		data[len(data)/2] ^= 0xff
		os.WriteFile(matches[0], data, 0o644)
	})

	_, err := ops.Prepare(w.ctx(), w.env, "", "v0.1.2")

	if err == nil || !strings.Contains(err.Error(), "the app's code signature is not valid") {
		t.Fatal(err)
	}
}

func TestAnAppSignedAdHocFailsTheTeam(t *testing.T) {
	onMac(t)

	w := newWorld(t, "0.1.2")
	w.released("0.1.2")
	w.changedZip("0.1.2", func(app string) {
		if _, err := w.p.Run(w.p.Dir, "codesign", "--force", "--deep", "--sign", "-", app); err != nil {
			t.Fatal(err)
		}
	})

	_, err := ops.Prepare(w.ctx(), w.env, "", "v0.1.2")

	if err == nil || !strings.Contains(err.Error(), "the app is signed by team '', not 2QN8MRJ9Q8") {
		t.Fatal(err)
	}
}

// The feed Build writes for the published 0.1.2 entry, signed by Sparkle's real
// sign_update, is the published feed up to its signature block: what makes the
// first real Apply's diff show only what it changes. If this fails, fix Build.
func TestSignedLayoutIsThePublishedOne(t *testing.T) {
	onMac(t)

	published, err := os.ReadFile("../appcast/testdata/published.xml")

	if err != nil {
		t.Fatal(err)
	}

	feed, err := appcast.Parse(published)

	if err != nil {
		t.Fatal(err)
	}

	stable, _, _ := feed.Slots()
	data, err := appcast.Build("gritse/zutto", feed.BundleID, stable, nil, feed)

	if err != nil {
		t.Fatal(err)
	}

	folder := t.TempDir()
	file := filepath.Join(folder, "appcast.xml")
	os.WriteFile(file, data, 0o644)
	sign := filepath.Join(os.Getenv("SPARKLE_BIN"), "sign_update")
	key := os.Getenv("ZUTTO_RELEASE_KEY")

	for _, arguments := range [][]string{{sign, "--ed-key-file", key, file}, {sign, "--ed-key-file", key, "--verify", file}} {
		if out, err := runProgram(arguments...); err != nil {
			t.Fatal(out, err)
		}
	}

	signed, _ := os.ReadFile(file)

	if got, want := appcast.SignedContent(signed), appcast.SignedContent(published); !bytes.Equal(got, want) {
		t.Fatalf("the signed layout is not the published one:\n--- published\n%s\n--- signed\n%s\n%s", want, got,
			ops.UnifiedDiff("published", "signed", string(want), string(got)))
	}

	back, err := appcast.Parse(signed)

	if err != nil || len(back.Entries) != 1 || back.Entries[0] != *stable {
		t.Fatalf("%v %+v", err, back)
	}

	// Signed again, the same bytes: Ed25519 is deterministic.
	again := filepath.Join(folder, "again.xml")
	os.WriteFile(again, data, 0o644)

	if out, err := runProgram(sign, "--ed-key-file", key, again); err != nil {
		t.Fatal(out, err)
	}

	if twice, _ := os.ReadFile(again); !bytes.Equal(twice, signed) {
		t.Fatal("signed twice, two files")
	}
}

func runProgram(argv ...string) (string, error) {
	result := run.Exec{}.Run(context.Background(), run.Command{Argv: argv})

	if !result.OK() {
		return result.Out + result.Err, errors.New(result.FirstLine())
	}

	return result.Out, nil
}
