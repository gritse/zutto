package ops

import (
	"context"
	"encoding/base64"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/gritse/zutto/Tools/release/internal/fakes"
	"github.com/gritse/zutto/Tools/release/internal/run"
	"github.com/gritse/zutto/Tools/release/internal/settings"
	"github.com/gritse/zutto/Tools/release/internal/sparkle"
)

const (
	head     = "13369d56d9f919991464a24748d9e623afc461a4"
	other    = "73ac5b993bc8dbb0021f708094b0f27e84a97b2f"
	tagObj   = "1111111111111111111111111111111111111111"
	pagesA   = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
	pagesB   = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
	newPages = "cccccccccccccccccccccccccccccccccccccccc"
	keychain = "gLjFOnbpXSBvWBCJyEMBaHaLVVJHddVLcDv3N9Qi8uA="
	team     = "2QN8MRJ9Q8"
)

// world is the fake runner set up as a repository whose main is one commit on the
// checkout and both remotes, version 0.1.4, with releases v0.1.3 (prerelease) and
// v0.1.2 (latest), and gh-pages on both at pagesA with a feed of 0.1.2.
type world struct {
	t        *testing.T
	f        *fakes.FakeRunner
	env      Env
	dir      string
	version  string
	origin   map[string]string // ref -> sha, as ls-remote prints
	github   map[string]string
	local    map[string]string // tag -> object
	releases string
	runs     string
	bodies   map[string]string
	plists   map[string]string // version -> Info.plist
	feeds    map[string]string // gh-pages commit -> appcast.xml
	steps    []Step
}

func newWorld(t *testing.T) *world {
	t.Helper()

	dir := t.TempDir()
	w := &world{
		t:       t,
		f:       fakes.NewRunner(t),
		dir:     dir,
		version: "0.1.4",
		origin:  map[string]string{"refs/heads/main": head, "refs/heads/gh-pages": pagesA, "refs/tags/v0.1.3": tagObj, "refs/tags/v0.1.3^{}": head},
		github:  map[string]string{"refs/heads/main": head, "refs/heads/gh-pages": pagesA, "refs/tags/v0.1.3": tagObj, "refs/tags/v0.1.3^{}": head},
		local:   map[string]string{"v0.1.3": tagObj},
		releases: `[{"tagName":"v0.1.3","name":"Zutto 0.1.3","isDraft":false,"isPrerelease":true,"isLatest":false,"publishedAt":"2026-12-17T17:18:35Z"},
			{"tagName":"v0.1.2","name":"Zutto 0.1.2","isDraft":false,"isPrerelease":false,"isLatest":true,"publishedAt":"2026-12-16T17:54:27Z"}]`,
		runs:   `[]`,
		bodies: map[string]string{"v0.1.3": "Built from " + head + " by [this run](u).\n", "v0.1.2": "Fixes.\n\nBuilt from abc by [this run](u).\n"},
		plists: map[string]string{"0.1.2": plist("0.1.2", "4", settings.ZuttoFeed, keychain), "0.1.3": plist("0.1.3", "7", settings.ZuttoFeed, keychain)},
		feeds:  map[string]string{pagesA: feed012()},
	}

	sparkleBin := filepath.Join(dir, "sparkle")
	os.MkdirAll(sparkleBin, 0o755)

	for _, tool := range []string{"sign_update", "generate_keys"} {
		os.WriteFile(filepath.Join(sparkleBin, tool), []byte("#!/bin/sh\n"), 0o755)
	}

	w.env = Env{
		Runner:     w.f,
		Settings:   settings.Production(),
		Repository: filepath.Join(dir, "work"),
		Cache:      filepath.Join(dir, "cache", "gh-pages"),
		Home:       dir,
		SparkleBin: sparkleBin,
		Getenv:     func(string) string { return "" },
		Now:        func() time.Time { return time.Date(2026, 12, 18, 10, 0, 0, 0, time.UTC) },
		Step:       func(s Step) { w.steps = append(w.steps, s) },
		Temp:       filepath.Join(dir, "tmp"),
	}
	os.MkdirAll(w.env.Temp, 0o755)
	w.answer()

	return w
}

func feed012() string {
	return `<?xml version="1.0" encoding="utf-8" standalone="yes"?><rss xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle" version="2.0">
  <channel>
    <title>Zutto</title>
    <sparkle:bundleIdentifier>com.secfolder.Zutto</sparkle:bundleIdentifier>
    <item>
      <title>Zutto 0.1.2</title>
      <sparkle:version>4</sparkle:version>
      <sparkle:shortVersionString>0.1.2</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>27.0</sparkle:minimumSystemVersion>
      <description sparkle:format="markdown">Fixes.</description>
      <pubDate>Wed, 16 Dec 2026 18:07:32 +0000</pubDate>
      <enclosure url="https://github.com/gritse/zutto/releases/download/v0.1.2/Zutto-0.1.2.zip" sparkle:edSignature="SIG-Zutto-0.1.2.zip" length="13" type="application/octet-stream"></enclosure>
    </item>
  </channel>
</rss><!-- sparkle-signatures:
edSignature: x
length: 1
-->
`
}

func plist(version, build, feed, key string) string {
	return fmt.Sprintf(`<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>com.secfolder.Zutto</string>
<key>CFBundleShortVersionString</key><string>%s</string>
<key>CFBundleVersion</key><string>%s</string>
<key>LSMinimumSystemVersion</key><string>27.0</string>
<key>SUFeedURL</key><string>%s</string>
<key>SUPublicEDKey</key><string>%s</string>
</dict></plist>`, version, build, feed, key)
}

func lsRemote(refs map[string]string) string {
	var b strings.Builder

	for ref, sha := range refs {
		b.WriteString(sha + "\t" + ref + "\n")
	}

	return b.String()
}

func ok(out string) run.Result { return run.Result{Out: out} }

func arg(command run.Command, after string) string {
	for index, argument := range command.Argv {
		if argument == after && index+1 < len(command.Argv) {
			return command.Argv[index+1]
		}
	}

	return ""
}

// answer sets the rules every test starts from; a test's own rules go first with
// f.Fail or f.Prepend.
func (w *world) answer() {
	f := w.f

	f.Answer("git rev-parse refs/heads/main^{commit}", func(run.Command) run.Result { return ok(head + "\n") })
	f.Answer("git for-each-ref", func(run.Command) run.Result {
		var b strings.Builder

		for name, object := range w.local {
			b.WriteString(name + "\t" + object + "\t" + head + "\n")
		}

		return ok(b.String())
	})
	f.Answer("git rev-parse", func(c run.Command) run.Result {
		ref := c.Argv[len(c.Argv)-1]

		if strings.HasPrefix(ref, "refs/tags/") {
			if object, has := w.local[strings.TrimPrefix(ref, "refs/tags/")]; has {
				return ok(object + "\n")
			}

			return run.Result{Status: 1}
		}

		return ok(newPages + "\n") // HEAD of the cache after a commit
	})
	f.Answer("git ls-remote origin", func(c run.Command) run.Result { return ok(filter(w.origin, c)) })
	f.Answer("git ls-remote github", func(c run.Command) run.Result { return ok(filter(w.github, c)) })
	f.Answer("git ls-remote https://example.com/zutto.git", func(c run.Command) run.Result { return ok(filter(w.origin, c)) })
	f.Answer("git ls-remote https://github.com/gritse/zutto.git", func(c run.Command) run.Result { return ok(filter(w.github, c)) })
	f.Answer("git show", func(c run.Command) run.Result {
		what := c.Argv[len(c.Argv)-1]

		if strings.HasSuffix(what, ":Zutto.xcodeproj/project.xcproj") {
			return ok(`"MARKETING_VERSION": "` + w.version + `",`)
		}

		if data, has := w.feeds[strings.TrimSuffix(what, ":appcast.xml")]; has {
			return ok(data)
		}

		return run.Result{Status: 128, Err: "fatal: path 'appcast.xml' does not exist\n"}
	})
	f.Answer("git ls-tree", func(c run.Command) run.Result {
		if _, has := w.feeds[c.Argv[len(c.Argv)-3]]; has {
			return ok("appcast.xml\n")
		}

		return ok("")
	})
	f.On("git remote get-url origin", ok("https://example.com/zutto.git\n"))
	f.On("git remote get-url --push origin", ok("https://example.com/zutto.git\n"))
	f.On("git remote get-url github", ok("https://github.com/gritse/zutto.git\n"))
	f.On("git remote get-url --push github", ok("https://github.com/gritse/zutto.git\n"))
	f.Answer("git init", func(c run.Command) run.Result {
		os.MkdirAll(filepath.Join(c.Argv[len(c.Argv)-1], ".git"), 0o755)

		return ok("")
	})
	f.Answer("git merge-base", func(c run.Command) run.Result { return run.Result{Status: 1} })
	f.Answer("gh release list", func(run.Command) run.Result { return ok(w.releases) })
	f.Answer("gh run list", func(run.Command) run.Result { return ok(w.runs) })
	f.Answer("gh release view", func(c run.Command) run.Result {
		tag := c.Argv[3]
		body, has := w.bodies[tag]

		if !has {
			return run.Result{Status: 1, Err: "release not found\n"}
		}

		v := strings.TrimPrefix(tag, "v")
		prerelease := strings.Contains(w.releases, `"tagName":"`+tag+`","name":"Zutto `+v+`","isDraft":false,"isPrerelease":true`)
		draft := strings.Contains(w.releases, `"tagName":"`+tag+`","name":"Zutto `+v+`","isDraft":true`)

		return ok(fmt.Sprintf(`{"tagName":%q,"isDraft":%v,"isPrerelease":%v,"body":%q,"assets":[{"name":"Zutto-%s.zip","size":12,"url":"u"}]}`, tag, draft, prerelease, body, v))
	})
	f.Answer("gh release download", func(c run.Command) run.Result {
		folder := arg(c, "-D")
		os.MkdirAll(folder, 0o755)
		os.WriteFile(filepath.Join(folder, arg(c, "-p")), []byte("zip of "+c.Argv[3]), 0o644)

		return ok("")
	})
	f.Answer("ditto", func(c run.Command) run.Result {
		os.MkdirAll(filepath.Join(c.Argv[len(c.Argv)-1], "Zutto.app", "Contents"), 0o755)

		return ok("")
	})
	f.On("codesign -dv", run.Result{Err: "Executable=x\nTeamIdentifier=" + team + "\n"})
	f.Answer("plutil", func(c run.Command) run.Result {
		path := c.Argv[len(c.Argv)-1]

		// The archive's folder is the slot's: read which version was downloaded there.
		entries, _ := os.ReadDir(filepath.Dir(filepath.Dir(filepath.Dir(filepath.Dir(path)))))

		for _, entry := range entries {
			name := entry.Name()

			if strings.HasPrefix(name, "Zutto-") && strings.HasSuffix(name, ".zip") {
				return ok(w.plists[strings.TrimSuffix(strings.TrimPrefix(name, "Zutto-"), ".zip")])
			}
		}

		return run.Result{Status: 1, Err: "no plist"}
	})
	f.On("generate_keys -p", ok(keychain+"\n"))
	f.Answer("sign_update -p", func(c run.Command) run.Result { return ok("SIG-" + filepath.Base(c.Argv[len(c.Argv)-1]) + "\n") })
	f.On("sign_update --verify", ok(""))
	f.Answer("sign_update", func(c run.Command) run.Result {
		path := c.Argv[len(c.Argv)-1]
		data, _ := os.ReadFile(path)
		os.WriteFile(path, append(data, []byte("<!-- sparkle-signatures:\nedSignature: "+strings.Join(c.Argv[1:3], " ")+"\nlength: 1\n-->\n")...), 0o644)

		return ok("")
	})
}

func filter(refs map[string]string, c run.Command) string {
	last := c.Argv[len(c.Argv)-1]

	if strings.HasPrefix(last, "refs/") {
		if sha, has := refs[last]; has {
			out := sha + "\t" + last + "\n"

			if peeled, has := refs[last+"^{}"]; has {
				out += peeled + "\t" + last + "^{}\n"
			}

			return out
		}

		return ""
	}

	return lsRemote(refs)
}

func (w *world) ctx() context.Context { return context.Background() }

// writes is the commands that write and reached the fake.
func (w *world) writes() []string {
	var said []string

	for _, command := range w.f.Writes() {
		said = append(said, command.String())
	}

	return said
}

func strs(commands []run.Command) []string {
	var said []string

	for _, command := range commands {
		said = append(said, command.String())
	}

	return said
}

func (w *world) trial() {
	seed := make([]byte, 32)

	for index := range seed {
		seed[index] = byte(index)
	}

	keyFile := filepath.Join(w.dir, "key.txt")
	os.WriteFile(keyFile, []byte(base64.StdEncoding.EncodeToString(seed)), 0o600)

	w.env.Settings = settings.Settings{
		Repository: "example/zutto-trial", Feed: "https://example.github.io/zutto-trial/appcast.xml", Branch: "main",
		Workflow: "release.yml", Team: team, KeyFile: keyFile, AppFeed: settings.ZuttoFeed, AppPublicKey: keychain, Trial: true,
	}
	w.f.Prepend("git remote get-url github", ok("git@github.com:example/zutto-trial.git\n"))
	w.f.Prepend("git ls-remote git@github.com:example/zutto-trial.git", ok(lsRemote(w.github)))
}

func contains(t *testing.T, text, want string) {
	t.Helper()

	if !strings.Contains(text, want) {
		t.Fatalf("%q\ndoes not say\n%q", text, want)
	}
}

func publicOfSeed(seed string) (string, error) {
	return sparkle.PublicKeyOfSeed(seed)
}
