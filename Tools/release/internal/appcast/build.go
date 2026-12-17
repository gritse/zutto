package appcast

import (
	"sort"
	"strconv"
	"strings"
)

// Build writes the feed of the two slots, either of which may be nil, laid out byte
// for byte as the Python tool's ElementTree did. An entry that is the same update as
// one of `before` keeps its date. The file is parsed back before it is handed out.
func Build(repository, bundleID string, stable, beta *Entry, before Feed) ([]byte, error) {
	if strings.TrimSpace(bundleID) == "" {
		return nil, refuse("the feed needs a bundle identifier")
	}

	if before.BundleID != "" && before.BundleID != bundleID {
		return nil, refuse("the feed is for %s, and this is for %s", before.BundleID, bundleID)
	}

	var entries []Entry

	for _, slot := range []struct {
		name  string
		entry *Entry
		beta  bool
	}{{"stable", stable, false}, {"beta", beta, true}} {
		if slot.entry == nil {
			continue
		}

		entry := *slot.entry
		entry.Beta = slot.beta
		entry.Channel = ""

		notes, err := CleanNotes(entry.Notes)

		if err != nil {
			return nil, refuse("the %s entry, %s: %v", slot.name, entry.Version, err)
		}

		entry.Notes = notes

		for _, old := range before.Entries {
			if old.Same(entry) && old.Date != "" {
				entry.Date = old.Date
			}
		}

		if err := checkEntry(slot.name, entry); err != nil {
			return nil, err
		}

		entries = append(entries, entry)
	}

	if len(entries) == 2 {
		if err := CheckPair(&entries[0], &entries[1]); err != nil {
			return nil, err
		}
	}

	sort.SliceStable(entries, func(i, j int) bool { return entries[i].Build > entries[j].Build })

	var b strings.Builder

	b.WriteString(`<?xml version="1.0" encoding="utf-8"?>` + "\n")
	b.WriteString(`<rss xmlns:sparkle="` + Sparkle + `" version="2.0">` + "\n")
	b.WriteString("  <channel>\n")
	b.WriteString("    <title>Zutto</title>\n")
	b.WriteString("    <sparkle:bundleIdentifier>" + escapeText(bundleID) + "</sparkle:bundleIdentifier>\n")

	releases := "https://github.com/" + repository + "/releases"

	for _, entry := range entries {
		b.WriteString("    <item>\n")
		element(&b, "title", "Zutto "+entry.Version)
		element(&b, "link", releases+"/tag/v"+entry.Version)
		element(&b, "sparkle:version", strconv.Itoa(entry.Build))
		element(&b, "sparkle:shortVersionString", entry.Version)
		element(&b, "sparkle:minimumSystemVersion", entry.MinimumSystem)

		if entry.Beta {
			element(&b, "sparkle:channel", "beta")
		}

		element(&b, "sparkle:fullReleaseNotesLink", releases)

		if entry.Notes != "" {
			b.WriteString(`      <description sparkle:format="markdown">` + escapeText(entry.Notes) + "</description>\n")
		}

		element(&b, "pubDate", entry.Date)
		b.WriteString(`      <enclosure url="` + escapeAttribute(entry.URL) + `" sparkle:edSignature="` + escapeAttribute(entry.Signature) +
			`" length="` + strconv.FormatInt(entry.Length, 10) + `" type="application/octet-stream" />` + "\n")
		b.WriteString("    </item>\n")
	}

	b.WriteString("  </channel>\n")
	b.WriteString("</rss>\n")

	data := []byte(b.String())
	back, err := Parse(data)

	if err != nil {
		return nil, refuse("the feed would not be well-formed XML (%v)", err)
	}

	if len(back.Entries) != len(entries) {
		return nil, refuse("the feed does not read back as written")
	}

	return data, nil
}

func element(b *strings.Builder, name, text string) {
	b.WriteString("      <" + name + ">" + escapeText(text) + "</" + name + ">\n")
}

var textEscaper = strings.NewReplacer("&", "&amp;", "<", "&lt;", ">", "&gt;")

var attributeEscaper = strings.NewReplacer("&", "&amp;", "<", "&lt;", ">", "&gt;", `"`, "&quot;", "\r", "&#13;", "\n", "&#10;", "\t", "&#09;")

func escapeText(text string) string { return textEscaper.Replace(text) }

func escapeAttribute(text string) string { return attributeEscaper.Replace(text) }
