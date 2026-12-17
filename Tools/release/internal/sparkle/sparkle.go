// Package sparkle is Sparkle's tools: where they are, the key that signs updates,
// and the argument lists that sign an archive and sign and verify the feed.
package sparkle

import (
	"crypto/ed25519"
	"encoding/base64"
	"fmt"
	"os"
	"path/filepath"
	"sort"
	"strings"

	"github.com/gritse/zutto/Tools/release/internal/run"
)

// InDerivedData is where a build of Zutto in Xcode leaves Sparkle's tools.
const InDerivedData = "Library/Developer/Xcode/DerivedData/Zutto-*/SourcePackages/artifacts/sparkle/Sparkle/bin"

// Tools is the folder of Sparkle's sign_update and generate_keys.
type Tools struct {
	Dir     string
	NamedBy string // what named the folder, to say when a tool is missing
}

// Find is Sparkle's folder: the flag's, else SPARKLE_BIN's, else the newest in
// Zutto's DerivedData. Both tools must be there.
func Find(flag, environment, home string) (Tools, error) {
	tools := Tools{Dir: flag, NamedBy: "--sparkle-bin"}

	if tools.Dir == "" {
		tools = Tools{Dir: environment, NamedBy: "SPARKLE_BIN"}
	}

	if tools.Dir == "" {
		found, _ := filepath.Glob(filepath.Join(home, InDerivedData))

		if len(found) == 0 {
			return Tools{}, fmt.Errorf("Sparkle's tools are not found in Zutto's DerivedData: build Zutto in Xcode once, or name Sparkle's bin folder with --sparkle-bin or SPARKLE_BIN")
		}

		sort.Slice(found, func(i, j int) bool { return modified(found[i]) > modified(found[j]) })
		tools = Tools{Dir: found[0], NamedBy: "Zutto's DerivedData"}
	}

	for _, tool := range []string{"sign_update", "generate_keys"} {
		info, err := os.Stat(filepath.Join(tools.Dir, tool))

		if err != nil || info.IsDir() || info.Mode()&0o111 == 0 {
			return Tools{}, fmt.Errorf("there is no %s in %s, which %s names", tool, tools.Dir, tools.NamedBy)
		}
	}

	return tools, nil
}

func modified(path string) int64 {
	info, err := os.Stat(path)

	if err != nil {
		return 0
	}

	return info.ModTime().UnixNano()
}

// Key is the key that signs: the Keychain's, by account, or a file's (a trial's,
// or test-feed's). Never both.
type Key struct {
	Account string
	File    string
}

// Arguments is how sign_update is told the key.
func (k Key) Arguments() []string {
	if k.File != "" {
		return []string{"--ed-key-file", k.File}
	}

	return []string{"--account", k.Account}
}

// String says which key it is.
func (k Key) String() string {
	if k.File != "" {
		return "the key in " + k.File
	}

	return "the Keychain's key, account " + k.Account
}

// PublicKey asks the Keychain for the public half of the key of an account.
func (t Tools) PublicKey(account string) run.Command {
	return run.Command{Argv: []string{filepath.Join(t.Dir, "generate_keys"), "--account", account, "-p"}}
}

// SignArchive prints an archive's signature alone.
func (t Tools) SignArchive(key Key, archive string) run.Command {
	return run.Command{Argv: append(append([]string{filepath.Join(t.Dir, "sign_update")}, key.Arguments()...), "-p", archive)}
}

// SignFeed signs the feed in place.
func (t Tools) SignFeed(key Key, feed string) run.Command {
	return run.Command{Argv: append(append([]string{filepath.Join(t.Dir, "sign_update")}, key.Arguments()...), feed)}
}

// VerifyFeed verifies the feed's signature.
func (t Tools) VerifyFeed(key Key, feed string) run.Command {
	return run.Command{Argv: append(append([]string{filepath.Join(t.Dir, "sign_update")}, key.Arguments()...), "--verify", feed)}
}

// PublicKeyOfFile is the public half of the key in a file: the base64 of a 32-byte
// seed, as Sparkle's tools take it.
func PublicKeyOfFile(path string) (string, error) {
	data, err := os.ReadFile(path)

	if err != nil {
		return "", fmt.Errorf("the key file cannot be read: %v", err)
	}

	public, err := PublicKeyOfSeed(string(data))

	if err != nil {
		return "", fmt.Errorf("the key file %s: %v", path, err)
	}

	return public, nil
}

// PublicKeyOfSeed is the public half of a base64 seed.
func PublicKeyOfSeed(text string) (string, error) {
	seed, err := base64.StdEncoding.DecodeString(strings.TrimSpace(text))

	if err != nil || len(seed) != ed25519.SeedSize {
		return "", fmt.Errorf("it is not the base64 of a 32-byte Ed25519 seed")
	}

	public := ed25519.NewKeyFromSeed(seed).Public().(ed25519.PublicKey)

	return base64.StdEncoding.EncodeToString(public), nil
}
