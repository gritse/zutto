package appcast

import (
	"bytes"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

const (
	repository = "gritse/zutto"
	bundleID   = "com.secfolder.Zutto"
	signature2 = "8YOYKuTzAWAPBOvxSM8iVR2nq25fp7XtbWBwmt77dQM2g3RHZYMf5vB+HD93ijVhBRG5heC2hZnmqLNiN5QaDA=="
	signature3 = "AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8gISIjJCUmJygpKissLS4vMDEyMzQ1Njc4OTo7PD0+Pw=="
	signature4 = "QEFCQ0RFRkdISUpLTE1OT1BRUlNUVVZXWFlaW1xdXl9gYWJjZGVmZ2hpamtsbW5vcHFyc3R1dnd4eXp7fH1+fw=="
)

func read(t *testing.T, name string) []byte {
	t.Helper()

	data, err := os.ReadFile(filepath.Join("testdata", name))

	if err != nil {
		t.Fatal(err)
	}

	return data
}

func entry(version string, build int, signature string, length int64, date string) *Entry {
	return &Entry{
		Version:       version,
		Build:         build,
		MinimumSystem: "27.0",
		URL:           "https://github.com/gritse/zutto/releases/download/v" + version + "/Zutto-" + version + ".zip",
		Signature:     signature,
		Length:        length,
		Date:          date,
	}
}

func v012() *Entry {
	return entry("0.1.2", 4, signature2, 13643617, "Wed, 16 Dec 2026 18:07:32 +0000")
}

func v013() *Entry {
	return entry("0.1.3", 7, signature3, 13700001, "Thu, 17 Dec 2026 18:00:00 +0000")
}

func same(t *testing.T, got []byte, golden string) {
	t.Helper()

	want := read(t, golden)

	if !bytes.Equal(got, want) {
		t.Fatalf("not the bytes of %s:\n--- got\n%s\n--- want\n%s", golden, got, want)
	}
}

func build(t *testing.T, stable, beta *Entry, before Feed) []byte {
	t.Helper()

	data, err := Build(repository, bundleID, stable, beta, before)

	if err != nil {
		t.Fatal(err)
	}

	return data
}

// The golden files were written by the Python tool's appcast.py before it was deleted.

func TestStableAloneIsThePythonToolsFile(t *testing.T) {
	same(t, build(t, v012(), nil, Feed{}), "stable-only.xml")
}

func TestStableAndBetaIsThePythonToolsFile(t *testing.T) {
	same(t, build(t, v012(), v013(), Feed{}), "stable-and-beta.xml")
}

func TestNotesAreThePythonToolsFile(t *testing.T) {
	stable := v013()
	stable.Notes = string(read(t, "notes-c.md"))
	beta := entry("0.1.4", 8, signature4, 13800002, "Fri, 18 Dec 2026 09:30:00 +0000")
	beta.Notes = string(read(t, "notes-b.md")) // with CRLF

	same(t, build(t, stable, beta, Feed{}), "notes.xml")
}

func TestNoSlotIsTheChannelAlone(t *testing.T) {
	same(t, build(t, nil, nil, Feed{}), "empty.xml")
}

func TestThePublishedFeedIsRead(t *testing.T) {
	feed, err := Parse(read(t, "published.xml"))

	if err != nil {
		t.Fatal(err)
	}

	if feed.BundleID != bundleID || len(feed.Entries) != 1 {
		t.Fatalf("%+v", feed)
	}

	got := feed.Entries[0]
	want := *v012()

	if got != want {
		t.Fatalf("%+v\n%+v", got, want)
	}

	// Rebuilt from what is published, it is the file that was signed.
	stable, beta, rest := feed.Slots()

	if beta != nil || rest != nil {
		t.Fatal(beta, rest)
	}

	same(t, build(t, stable, nil, feed), "stable-only.xml")
}

func TestEveryGoldenFileReadsBack(t *testing.T) {
	for _, name := range []string{"stable-only.xml", "stable-and-beta.xml", "notes.xml", "empty.xml"} {
		feed, err := Parse(read(t, name))

		if err != nil || feed.BundleID != bundleID {
			t.Errorf("%s: %v %+v", name, err, feed)
		}
	}

	feed, _ := Parse(read(t, "notes.xml"))
	stable, beta, _ := feed.Slots()

	if !strings.Contains(stable.Notes, "`a < b` is \"true\"") || beta.Notes != "Beta notes,\nwith CRLF & more." || !beta.Beta || stable.Beta {
		t.Fatalf("%q %q", stable.Notes, beta.Notes)
	}
}

func TestAnUnchangedEntryKeepsItsDate(t *testing.T) {
	before := Feed{BundleID: bundleID, Entries: []Entry{*v012()}}
	again := v012()
	again.Date = "Fri, 18 Dec 2026 10:00:00 +0000"
	again.Notes = "New notes keep the date too."

	data := build(t, again, nil, before)

	if !bytes.Contains(data, []byte("Wed, 16 Dec 2026 18:07:32 +0000")) || bytes.Contains(data, []byte("Fri, 18 Dec")) {
		t.Fatalf("%s", data)
	}
}

func TestAPromotedBetaIsDatedAnew(t *testing.T) {
	before := Feed{BundleID: bundleID, Entries: []Entry{*v012(), *v013()}}
	before.Entries[1].Beta = true
	promoted := v013()
	promoted.Date = "Fri, 18 Dec 2026 10:00:00 +0000"

	data := build(t, promoted, nil, before)

	if !bytes.Contains(data, []byte("Fri, 18 Dec 2026 10:00:00 +0000")) || bytes.Contains(data, []byte("<sparkle:channel>")) {
		t.Fatalf("%s", data)
	}
}

func TestTheSameSlotsTwiceAreTheSameBytes(t *testing.T) {
	first := build(t, v012(), v013(), Feed{})
	feed, err := Parse(first)

	if err != nil {
		t.Fatal(err)
	}

	stable, beta, _ := feed.Slots()
	stable.Date, beta.Date = "", ""

	if second := build(t, stable, beta, feed); !bytes.Equal(first, second) {
		t.Fatalf("%s\n%s", first, second)
	}
}

func TestBetaNamesItsChannelAndStableDoesNot(t *testing.T) {
	data := string(build(t, v012(), v013(), Feed{}))

	if strings.Count(data, "<sparkle:channel>beta</sparkle:channel>") != 1 {
		t.Fatal(data)
	}

	item := data[strings.Index(data, "<title>Zutto 0.1.3"):strings.Index(data, "<title>Zutto 0.1.2")]

	if !strings.Contains(item, "<sparkle:channel>beta") {
		t.Fatal(item)
	}
}

func TestBetaThatIsNotNewerThanStableIsRefusedAndBothAreNamed(t *testing.T) {
	cases := []struct {
		stable, beta *Entry
		says         string
	}{
		{v013(), v012(), "not newer"},
		{v012(), entry("0.1.3", 4, signature3, 1, "d"), "build number"},
		{v012(), entry("0.1.2", 9, signature3, 1, "d"), "version or the build number"},
		{v012(), entry("0.1.3", 3, signature3, 1, "d"), "out of order"},
	}

	for _, c := range cases {
		_, err := Build(repository, bundleID, c.stable, c.beta, Feed{})

		if err == nil || !strings.Contains(err.Error(), c.says) || !strings.Contains(err.Error(), c.stable.Version) || !strings.Contains(err.Error(), c.beta.Label()) {
			t.Errorf("%v", err)
		}
	}
}

func TestVersionThatIsNotNumbersIsRefused(t *testing.T) {
	if _, err := Build(repository, bundleID, entry("0.1.x", 4, signature2, 1, "d"), nil, Feed{}); err == nil {
		t.Fatal("taken")
	}
}

func TestBuildThatIsNotAWholeNumberFromOneIsRefused(t *testing.T) {
	if _, err := Build(repository, bundleID, entry("0.1.2", 0, signature2, 1, "d"), nil, Feed{}); err == nil {
		t.Fatal("taken")
	}
}

func TestAnotherBundleIdentifierIsRefused(t *testing.T) {
	_, err := Build(repository, "com.secfolder.Zutto.debug", v012(), nil, Feed{BundleID: bundleID})

	if err == nil || !strings.Contains(err.Error(), "com.secfolder.Zutto.debug") || !strings.Contains(err.Error(), "is for com.secfolder.Zutto,") {
		t.Fatal(err)
	}
}

func TestNotesWithCharactersXMLCannotCarryAreRefused(t *testing.T) {
	for _, notes := range []string{"bell \x07", "nul \x00", "\xff\xfe not UTF-8", "\uFFFE"} {
		stable := v012()
		stable.Notes = notes

		if _, err := Build(repository, bundleID, stable, nil, Feed{}); err == nil {
			t.Errorf("%q was taken", notes)
		}
	}
}

func TestEmptyNotesHaveNoDescription(t *testing.T) {
	stable := v012()
	stable.Notes = "  \n\n "

	if data := build(t, stable, nil, Feed{}); bytes.Contains(data, []byte("description")) {
		t.Fatalf("%s", data)
	}
}

func TestSlotsTakeTheHighestOfEachAndTheRestIsSaid(t *testing.T) {
	old := entry("0.1.1", 3, "s", 1, "d")
	other := entry("0.1.5", 9, "s", 1, "d")
	other.Channel = "nightly"
	beta := v013()
	beta.Beta = true
	feed := Feed{Entries: []Entry{*old, *v012(), *beta, *other}}

	stable, gotBeta, rest := feed.Slots()

	if stable.Version != "0.1.2" || gotBeta.Version != "0.1.3" || len(rest) != 2 || rest[0].Version != "0.1.1" || rest[1].Version != "0.1.5" {
		t.Fatal(stable, gotBeta, rest)
	}
}

func TestAFileThatIsNotAFeedIsRefused(t *testing.T) {
	for _, text := range []string{"", "<html></html>", "<rss version=\"2.0\"></rss>", "not xml"} {
		if _, err := Parse([]byte(text)); err == nil {
			t.Errorf("%q was taken", text)
		}
	}
}

func TestTheSignatureBlockIsNotContent(t *testing.T) {
	data := read(t, "published.xml")
	content := SignedContent(data)

	if !bytes.HasSuffix(content, []byte("</rss>")) || len(content) != 1258 {
		t.Fatalf("%d %q", len(content), content[len(content)-20:])
	}

	if got := SignedContent([]byte("<rss/>")); string(got) != "<rss/>" {
		t.Fatal(string(got))
	}
}
