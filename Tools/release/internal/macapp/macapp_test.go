package macapp

import (
	"strings"
	"testing"
)

const describe = `Executable=/w/stable/unpacked/Zutto.app/Contents/MacOS/Zutto
Identifier=com.secfolder.Zutto
Format=app bundle with Mach-O universal (x86_64 arm64)
CodeDirectory v=20500 size=12345 flags=0x10000(runtime) hashes=375+7 location=embedded
Signature size=9061
Timestamp=17 Dec 2026 at 17:14:02
Info.plist entries=38
TeamIdentifier=2QN8MRJ9Q8
Runtime Version=27.2.0
Sealed Resources version=2 rules=13 files=40
Internal requirements count=1 size=208
`

func TestTheTeamIsWhatCodesignSays(t *testing.T) {
	if got := TeamOf(describe); got != "2QN8MRJ9Q8" {
		t.Fatal(got)
	}

	if got := TeamOf(strings.Replace(describe, "TeamIdentifier=2QN8MRJ9Q8", "TeamIdentifier=not set", 1)); got != "" {
		t.Fatal(got)
	}

	if got := TeamOf("Executable=/x\nSignature=adhoc\n"); got != "" {
		t.Fatal(got)
	}
}

const plist = `<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleIdentifier</key>
	<string>com.secfolder.Zutto</string>
	<key>CFBundleShortVersionString</key>
	<string>0.1.3</string>
	<key>CFBundleSupportedPlatforms</key>
	<array>
		<string>MacOSX</string>
	</array>
	<key>CFBundleVersion</key>
	<string>7</string>
	<key>LSMinimumSystemVersion</key>
	<string>27.0</string>
	<key>NSAppTransportSecurity</key>
	<dict>
		<key>SUFeedURL</key>
		<string>inner, not the app's</string>
	</dict>
	<key>SUEnableInstallerLauncherService</key>
	<true/>
	<key>SUFeedURL</key>
	<string>https://gritse.github.io/zutto/appcast.xml</string>
	<key>SUPublicEDKey</key>
	<string>gLjFOnbpXSBvWBCJyEMBaHaLVVJHddVLcDv3N9Qi8uA=</string>
</dict>
</plist>
`

func TestTheInfoPlistIsRead(t *testing.T) {
	info, err := ParseInfo(plist)

	if err != nil {
		t.Fatal(err)
	}

	want := Info{"0.1.3", "7", "27.0", "com.secfolder.Zutto", "https://gritse.github.io/zutto/appcast.xml", "gLjFOnbpXSBvWBCJyEMBaHaLVVJHddVLcDv3N9Qi8uA="}

	if info != want {
		t.Fatalf("%+v", info)
	}
}

func TestAMissingKeyIsNamed(t *testing.T) {
	for _, key := range InfoKeys {
		at := strings.LastIndex(plist, "<key>"+key+"</key>")
		text := plist[:at] + "<key>Other" + plist[at+len("<key>"):]

		if _, err := ParseInfo(text); err == nil || !strings.HasSuffix(err.Error(), "has no "+key) {
			t.Errorf("%s: %v", key, err)
		}
	}
}

func TestAFileThatIsNotAPlistIsSaid(t *testing.T) {
	for _, text := range []string{"bplist00\x00\x01", "<html></html>", "<plist><array/></plist>", "<plist><dict><string>x</string></dict></plist>"} {
		if _, err := ParseInfo(text); err == nil || !strings.Contains(err.Error(), "cannot be read") {
			t.Errorf("%q: %v", text, err)
		}
	}
}

func TestTheArgumentLists(t *testing.T) {
	cases := map[string]string{
		Unpack("/w/z.zip", "/w/u").String():      "ditto -x -k /w/z.zip /w/u",
		VerifySignature("/a/Zutto.app").String(): "codesign --verify --deep --strict /a/Zutto.app",
		Describe("/a/Zutto.app").String():        "codesign -dv /a/Zutto.app",
		Gatekeeper("/a/Zutto.app").String():      "spctl --assess --type execute /a/Zutto.app",
		Ticket("/a/Zutto.app").String():          "xcrun stapler validate /a/Zutto.app",
		PlistXML("/a/Info.plist").String():       "plutil -convert xml1 -o - /a/Info.plist",
	}

	for got, want := range cases {
		if got != want {
			t.Errorf("\n got %s\nwant %s", got, want)
		}
	}
}
