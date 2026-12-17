// Package macapp is the checks of the app in a release's archive: the argument lists
// of the Mac's own tools and the parsers of what they print.
package macapp

import (
	"bytes"
	"encoding/xml"
	"fmt"
	"io"
	"regexp"
	"strings"

	"github.com/gritse/zutto/Tools/release/internal/run"
)

// Unpack unpacks a zip as Finder does.
func Unpack(zip, folder string) run.Command {
	return run.Command{Argv: []string{"ditto", "-x", "-k", zip, folder}}
}

// VerifySignature checks the app's code signature, all of it.
func VerifySignature(app string) run.Command {
	return run.Command{Argv: []string{"codesign", "--verify", "--deep", "--strict", app}}
}

// Describe prints the app's signature, its team among it, on stderr.
func Describe(app string) run.Command {
	return run.Command{Argv: []string{"codesign", "-dv", app}}
}

// Gatekeeper asks whether Gatekeeper lets the app run.
func Gatekeeper(app string) run.Command {
	return run.Command{Argv: []string{"spctl", "--assess", "--type", "execute", app}}
}

// Ticket checks the app's stapled notarization ticket.
func Ticket(app string) run.Command {
	return run.Command{Argv: []string{"xcrun", "stapler", "validate", app}}
}

// PlistXML prints a property list as XML, whatever its format on disk.
func PlistXML(path string) run.Command {
	return run.Command{Argv: []string{"plutil", "-convert", "xml1", "-o", "-", path}}
}

var teamLine = regexp.MustCompile(`(?m)^TeamIdentifier=(.*)$`)

// TeamOf is the team in what `codesign -dv` printed; "" when it says none.
func TeamOf(stderr string) string {
	match := teamLine.FindStringSubmatch(stderr)

	if match == nil {
		return ""
	}

	team := strings.TrimSpace(match[1])

	if team == "not set" {
		return ""
	}

	return team
}

// Info is what the app says of itself.
type Info struct {
	ShortVersion  string // CFBundleShortVersionString
	Build         string // CFBundleVersion
	MinimumSystem string // LSMinimumSystemVersion
	BundleID      string // CFBundleIdentifier
	FeedURL       string // SUFeedURL
	PublicKey     string // SUPublicEDKey
}

// InfoKeys is the keys the app's Info.plist must have, in the order they are checked.
var InfoKeys = []string{"CFBundleShortVersionString", "CFBundleVersion", "LSMinimumSystemVersion", "CFBundleIdentifier", "SUFeedURL", "SUPublicEDKey"}

// ParseInfo reads the app's Info.plist, as XML. A key that is not there is named.
func ParseInfo(text string) (Info, error) {
	values, err := ParsePlist(text)

	if err != nil {
		return Info{}, err
	}

	for _, key := range InfoKeys {
		if _, ok := values[key]; !ok {
			return Info{}, fmt.Errorf("the app's Info.plist has no %s", key)
		}
	}

	return Info{
		ShortVersion:  values["CFBundleShortVersionString"],
		Build:         values["CFBundleVersion"],
		MinimumSystem: values["LSMinimumSystemVersion"],
		BundleID:      values["CFBundleIdentifier"],
		FeedURL:       values["SUFeedURL"],
		PublicKey:     values["SUPublicEDKey"],
	}, nil
}

// ParsePlist reads the top-level dictionary of an XML property list: each key whose
// value is a string, a number, a date or a boolean, as text. Arrays and dictionaries
// inside it are passed over.
func ParsePlist(text string) (map[string]string, error) {
	decoder := xml.NewDecoder(strings.NewReader(text))
	decoder.Strict = true
	decoder.Entity = xml.HTMLEntity

	values := map[string]string{}
	depth := 0
	inDict := false
	key := ""
	sawPlist := false

	for {
		token, err := decoder.Token()

		if err == io.EOF {
			break
		}

		if err != nil {
			return nil, fmt.Errorf("the app's Info.plist cannot be read: %v", err)
		}

		switch element := token.(type) {
		case xml.StartElement:
			depth++

			switch {
			case depth == 1:
				if element.Name.Local != "plist" {
					return nil, fmt.Errorf("the app's Info.plist cannot be read: it is not a property list")
				}

				sawPlist = true
			case depth == 2:
				if element.Name.Local != "dict" {
					return nil, fmt.Errorf("the app's Info.plist cannot be read: it is not a dictionary")
				}

				inDict = true
			case depth == 3 && inDict:
				name := element.Name.Local

				if name == "key" {
					text, err := elementText(decoder)

					if err != nil {
						return nil, err
					}

					key = text
					depth--

					continue
				}

				if key == "" {
					return nil, fmt.Errorf("the app's Info.plist cannot be read: a value without a key")
				}

				switch name {
				case "string", "integer", "real", "date":
					text, err := elementText(decoder)

					if err != nil {
						return nil, err
					}

					values[key] = text
					depth--
				case "true", "false":
					values[key] = name

					if err := decoder.Skip(); err != nil {
						return nil, fmt.Errorf("the app's Info.plist cannot be read: %v", err)
					}

					depth--
				default:
					if err := decoder.Skip(); err != nil {
						return nil, fmt.Errorf("the app's Info.plist cannot be read: %v", err)
					}

					depth--
				}

				key = ""
			}
		case xml.EndElement:
			depth--
		}
	}

	if !sawPlist || !inDict {
		return nil, fmt.Errorf("the app's Info.plist cannot be read: it is not a property list")
	}

	return values, nil
}

func elementText(decoder *xml.Decoder) (string, error) {
	var text bytes.Buffer

	for {
		token, err := decoder.Token()

		if err != nil {
			return "", fmt.Errorf("the app's Info.plist cannot be read: %v", err)
		}

		switch element := token.(type) {
		case xml.CharData:
			text.Write(element)
		case xml.EndElement:
			return text.String(), nil
		case xml.StartElement:
			return "", fmt.Errorf("the app's Info.plist cannot be read: <%s> inside a value", element.Name.Local)
		}
	}
}
