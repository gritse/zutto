package sparkle

import (
	"crypto/ed25519"
	"encoding/base64"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

func tools(t *testing.T, folder string, names ...string) {
	t.Helper()

	if err := os.MkdirAll(folder, 0o755); err != nil {
		t.Fatal(err)
	}

	for _, name := range names {
		if err := os.WriteFile(filepath.Join(folder, name), []byte("#!/bin/sh\n"), 0o755); err != nil {
			t.Fatal(err)
		}
	}
}

func TestTheFlagOrSparkleBinNamesTheFolder(t *testing.T) {
	dir := t.TempDir()
	tools(t, filepath.Join(dir, "a"), "sign_update", "generate_keys")
	tools(t, filepath.Join(dir, "b"), "sign_update", "generate_keys")

	if found, err := Find(filepath.Join(dir, "a"), filepath.Join(dir, "b"), dir); err != nil || found.Dir != filepath.Join(dir, "a") {
		t.Fatal(found, err)
	}

	if found, err := Find("", filepath.Join(dir, "b"), dir); err != nil || found.Dir != filepath.Join(dir, "b") {
		t.Fatal(found, err)
	}
}

func TestAFolderWithoutAToolNamesIt(t *testing.T) {
	dir := t.TempDir()
	tools(t, dir, "sign_update")

	_, err := Find("", dir, dir)

	if err == nil || !strings.Contains(err.Error(), "no generate_keys in "+dir+", which SPARKLE_BIN names") {
		t.Fatal(err)
	}
}

func TestWithoutAFolderTheToolsAreTheNewestInZuttosDerivedData(t *testing.T) {
	home := t.TempDir()
	older := filepath.Join(home, "Library/Developer/Xcode/DerivedData/Zutto-aaa/SourcePackages/artifacts/sparkle/Sparkle/bin")
	newer := filepath.Join(home, "Library/Developer/Xcode/DerivedData/Zutto-bbb/SourcePackages/artifacts/sparkle/Sparkle/bin")
	tools(t, older, "sign_update", "generate_keys")
	tools(t, newer, "sign_update", "generate_keys")
	os.Chtimes(older, time.Now().Add(-time.Hour), time.Now().Add(-time.Hour))

	if found, err := Find("", "", home); err != nil || found.Dir != newer || found.NamedBy != "Zutto's DerivedData" {
		t.Fatal(found, err)
	}
}

func TestWithoutAnyFolderItSaysWhereToBuild(t *testing.T) {
	_, err := Find("", "", t.TempDir())

	if err == nil || !strings.Contains(err.Error(), "build Zutto in Xcode once") {
		t.Fatal(err)
	}
}

func TestThePublicKeyOfASeed(t *testing.T) {
	// A seed made for this test, never the real test key.
	seed := make([]byte, 32)

	for index := range seed {
		seed[index] = byte(index * 7)
	}

	want := base64.StdEncoding.EncodeToString(ed25519.NewKeyFromSeed(seed).Public().(ed25519.PublicKey))
	path := filepath.Join(t.TempDir(), "key.txt")
	os.WriteFile(path, []byte(base64.StdEncoding.EncodeToString(seed)+"\n"), 0o600)

	if got, err := PublicKeyOfFile(path); err != nil || got != want {
		t.Fatal(got, err)
	}

	if want != "TQ7DoNA/7/+TqbzOKiS0BtRvRK7/H3eH2u2xPKr6QCw=" {
		t.Fatalf("the known public half changed: %s", want)
	}
}

func TestAKeyFileOfAnotherLengthIsRefused(t *testing.T) {
	for _, text := range []string{base64.StdEncoding.EncodeToString(make([]byte, 31)), base64.StdEncoding.EncodeToString(make([]byte, 96)), "not base64!"} {
		if _, err := PublicKeyOfSeed(text); err == nil {
			t.Errorf("%q was taken", text)
		}
	}
}

func TestTheArgumentLists(t *testing.T) {
	tools := Tools{Dir: "/s"}
	keychain := Key{Account: "zutto"}
	file := Key{File: "/k.txt"}
	cases := map[string]string{
		tools.PublicKey("zutto").String():                "/s/generate_keys --account zutto -p",
		tools.SignArchive(keychain, "/w/z.zip").String(): "/s/sign_update --account zutto -p /w/z.zip",
		tools.SignArchive(file, "/w/z.zip").String():     "/s/sign_update --ed-key-file /k.txt -p /w/z.zip",
		tools.SignFeed(keychain, "/w/a.xml").String():    "/s/sign_update --account zutto /w/a.xml",
		tools.VerifyFeed(file, "/w/a.xml").String():      "/s/sign_update --ed-key-file /k.txt --verify /w/a.xml",
	}

	for got, want := range cases {
		if got != want {
			t.Errorf("\n got %s\nwant %s", got, want)
		}
	}
}
