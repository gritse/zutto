package appcast

import (
	"bytes"
	"encoding/xml"
	"fmt"
	"strconv"
	"strings"

	"github.com/gritse/zutto/Tools/release/internal/version"
)

type rssFile struct {
	XMLName xml.Name     `xml:"rss"`
	Channel *channelFile `xml:"channel"`
}

type channelFile struct {
	BundleID string     `xml:"http://www.andymatuschak.org/xml-namespaces/sparkle bundleIdentifier"`
	Items    []itemFile `xml:"item"`
}

type itemFile struct {
	Version       string         `xml:"http://www.andymatuschak.org/xml-namespaces/sparkle version"`
	Short         string         `xml:"http://www.andymatuschak.org/xml-namespaces/sparkle shortVersionString"`
	MinimumSystem string         `xml:"http://www.andymatuschak.org/xml-namespaces/sparkle minimumSystemVersion"`
	Channel       string         `xml:"http://www.andymatuschak.org/xml-namespaces/sparkle channel"`
	Description   *string        `xml:"description"`
	Date          string         `xml:"pubDate"`
	Enclosure     *enclosureFile `xml:"enclosure"`
}

type enclosureFile struct {
	URL       string `xml:"url,attr"`
	Signature string `xml:"http://www.andymatuschak.org/xml-namespaces/sparkle edSignature,attr"`
	Length    string `xml:"length,attr"`
}

// SignedContent is the feed without the signature block that sign_update puts at
// its end: what the block's signature covers.
func SignedContent(data []byte) []byte {
	prefix := []byte("<!-- sparkle-signatures:\n")
	at := bytes.LastIndex(data, prefix)

	if at < 0 || !bytes.Contains(data[at+len(prefix):], []byte("-->")) {
		return data
	}

	return data[:at]
}

// Parse reads a feed as it is published (sign_update's serialization, its comment
// and its signature block) or as Build writes it.
func Parse(data []byte) (Feed, error) {
	var file rssFile

	decoder := xml.NewDecoder(bytes.NewReader(SignedContent(data)))
	decoder.Strict = true

	if err := decoder.Decode(&file); err != nil {
		return Feed{}, fmt.Errorf("the feed cannot be read as XML: %v", err)
	}

	if file.XMLName.Local != "rss" || file.Channel == nil {
		return Feed{}, fmt.Errorf("the file is not an RSS feed with a channel")
	}

	feed := Feed{BundleID: strings.TrimSpace(file.Channel.BundleID)}

	for _, item := range file.Channel.Items {
		entry := Entry{
			Version:       strings.TrimSpace(item.Short),
			MinimumSystem: strings.TrimSpace(item.MinimumSystem),
			Date:          strings.TrimSpace(item.Date),
		}

		build, err := version.Build(strings.TrimSpace(item.Version))

		if err != nil {
			return Feed{}, fmt.Errorf("an entry of the feed (%s): %v", entry.Version, err)
		}

		entry.Build = build

		if !version.Valid(entry.Version) {
			return Feed{}, fmt.Errorf("an entry of the feed (build %d) has %q, not a version of numbers and dots", build, entry.Version)
		}

		switch channel := strings.TrimSpace(item.Channel); channel {
		case "":
		case "beta":
			entry.Beta = true
		default:
			entry.Channel = channel
		}

		if item.Description != nil {
			entry.Notes = *item.Description
		}

		if item.Enclosure == nil {
			return Feed{}, fmt.Errorf("the entry of %s has no enclosure", entry.Version)
		}

		entry.URL = item.Enclosure.URL
		entry.Signature = item.Enclosure.Signature

		if item.Enclosure.Length != "" {
			length, err := strconv.ParseInt(item.Enclosure.Length, 10, 64)

			if err != nil || length < 0 {
				return Feed{}, fmt.Errorf("the entry of %s has a length that is not a number: %q", entry.Version, item.Enclosure.Length)
			}

			entry.Length = length
		}

		feed.Entries = append(feed.Entries, entry)
	}

	return feed, nil
}
