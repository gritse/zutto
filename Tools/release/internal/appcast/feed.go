// Package appcast is the feed Sparkle reads: what it holds (two slots, stable and
// beta), how it is read from what is published, and how it is written, byte for byte
// as the earlier Python tool wrote it, so that Sparkle's sign_update, which
// re-serializes what it signs, gives what is published for an entry that did not
// change.
package appcast

import (
	"fmt"
	"time"
)

// Sparkle is the namespace of Sparkle's elements.
const Sparkle = "http://www.andymatuschak.org/xml-namespaces/sparkle"

// DateLayout is pubDate's layout, always in UTC.
const DateLayout = "Mon, 02 Jan 2006 15:04:05 -0700"

// Entry is one item of the feed.
type Entry struct {
	Version       string // sparkle:shortVersionString
	Build         int    // sparkle:version
	Beta          bool   // <sparkle:channel>beta</sparkle:channel>
	Channel       string // a channel other than beta, as read; never written
	MinimumSystem string
	URL           string
	Signature     string
	Length        int64
	Notes         string // markdown; "" is no <description>
	Date          string // pubDate
}

// Feed is what the file holds.
type Feed struct {
	BundleID string
	Entries  []Entry
}

// Date is pubDate for a time.
func Date(t time.Time) string {
	return t.UTC().Format(DateLayout)
}

// Slots is the stable entry (the one without a channel with the highest build
// number), the beta entry (the beta one with the highest), and the others.
func (f Feed) Slots() (stable, beta *Entry, rest []Entry) {
	for index := range f.Entries {
		entry := f.Entries[index]

		switch {
		case entry.Channel != "":
		case entry.Beta:
			if beta == nil || entry.Build > beta.Build {
				beta = &f.Entries[index]
			}
		default:
			if stable == nil || entry.Build > stable.Build {
				stable = &f.Entries[index]
			}
		}
	}

	for index := range f.Entries {
		entry := &f.Entries[index]

		if entry != stable && entry != beta {
			rest = append(rest, *entry)
		}
	}

	if stable != nil {
		copied := *stable
		stable = &copied
	}

	if beta != nil {
		copied := *beta
		beta = &copied
	}

	return stable, beta, rest
}

// Same says whether two entries are the same update: the same numbers, channel,
// least macOS, archive, signature and length. Notes and the date may differ.
func (e Entry) Same(other Entry) bool {
	return e.Version == other.Version && e.Build == other.Build && e.Beta == other.Beta && e.Channel == other.Channel &&
		e.MinimumSystem == other.MinimumSystem && e.URL == other.URL && e.Signature == other.Signature && e.Length == other.Length
}

// Label is the entry as the screens say it: "0.1.3 (build 7)".
func (e Entry) Label() string {
	return fmt.Sprintf("%s (build %d)", e.Version, e.Build)
}
