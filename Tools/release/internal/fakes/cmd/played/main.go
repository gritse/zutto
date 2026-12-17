// played is the programs the integration tests and the playground play, one binary
// that acts by the name it is called as: gh always, and where the Mac's own are
// missing ditto, codesign, spctl, xcrun, plutil and Sparkle's sign_update and
// generate_keys. gh keeps its releases and runs in the JSON file PLAYED_STATE and
// appends every call to PLAYED_STATE's log, one JSON line each.
package main

import (
	"archive/zip"
	"bytes"
	"crypto/ed25519"
	"encoding/base64"
	"encoding/json"
	"fmt"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"strings"
	"time"
)

func main() {
	name := filepath.Base(os.Args[0])
	arguments := os.Args[1:]

	if name == "played" && len(arguments) > 0 {
		name, arguments = arguments[0], arguments[1:]
	}

	var err error

	switch name {
	case "gh":
		err = gh(arguments)
	case "ditto":
		err = ditto(arguments)
	case "codesign":
		err = codesign(arguments)
	case "spctl", "xcrun":
		err = nil
	case "plutil":
		err = plutil(arguments)
	case "sign_update":
		err = signUpdate(arguments)
	case "generate_keys":
		err = generateKeys(arguments)
	default:
		err = fmt.Errorf("played does not play %s", name)
	}

	if err != nil {
		fmt.Fprintln(os.Stderr, err.Error())

		var status exitStatus

		if s, ok := err.(exitStatus); ok {
			status = s
		} else {
			status = exitStatus{1, ""}
		}

		os.Exit(status.code)
	}
}

type exitStatus struct {
	code int
	text string
}

func (e exitStatus) Error() string { return e.text }

// State is gh's world.
type State struct {
	Repository  string    `json:"repository"`
	GitHub      string    `json:"github"`      // the bare repository gh's tags are read from
	Zips        string    `json:"zips"`        // the archives a run publishes
	Attestation string    `json:"attestation"` // "pass", or the text it fails with
	Releases    []Release `json:"releases"`
	Runs        []Run     `json:"runs"`
	NextRunID   int64     `json:"nextRunId"`
	Fail        string    `json:"fail"` // a call that begins with it fails (gh's own words)
	Slow        int       `json:"slow"` // seconds a download takes, to stop one
}

type Release struct {
	TagName      string    `json:"tagName"`
	Name         string    `json:"name"`
	IsDraft      bool      `json:"isDraft"`
	IsPrerelease bool      `json:"isPrerelease"`
	IsLatest     bool      `json:"isLatest"`
	IsImmutable  bool      `json:"isImmutable"`
	PublishedAt  time.Time `json:"publishedAt"`
	Body         string    `json:"body"`
	Assets       []Asset   `json:"assets"`
}

type Asset struct {
	Name string `json:"name"`
	Size int64  `json:"size"`
	URL  string `json:"url"`
}

type Run struct {
	DatabaseID int64     `json:"databaseId"`
	HeadBranch string    `json:"headBranch"`
	HeadSha    string    `json:"headSha"`
	Status     string    `json:"status"`
	Conclusion string    `json:"conclusion"`
	CreatedAt  time.Time `json:"createdAt"`
	URL        string    `json:"url"`
	Event      string    `json:"event"`
}

func statePath() string { return os.Getenv("PLAYED_STATE") }

func load() (State, error) {
	var state State
	data, err := os.ReadFile(statePath())

	if err != nil {
		return state, fmt.Errorf("played gh: no state: %v", err)
	}

	return state, json.Unmarshal(data, &state)
}

func save(state State) error {
	data, err := json.MarshalIndent(state, "", "  ")

	if err != nil {
		return err
	}

	return os.WriteFile(statePath(), data, 0o644)
}

func logCall(arguments []string) {
	file, err := os.OpenFile(statePath()+".log", os.O_APPEND|os.O_CREATE|os.O_WRONLY, 0o644)

	if err != nil {
		return
	}

	defer file.Close()

	line, _ := json.Marshal(map[string]any{"argv": arguments, "token": os.Getenv("GH_TOKEN") != ""})
	file.Write(append(line, '\n'))
}

func option(arguments []string, name string) string {
	for index, argument := range arguments {
		if argument == name && index+1 < len(arguments) {
			return arguments[index+1]
		}

		if strings.HasPrefix(argument, name+"=") {
			return strings.TrimPrefix(argument, name+"=")
		}
	}

	return ""
}

func has(arguments []string, name string) bool {
	for _, argument := range arguments {
		if argument == name || strings.HasPrefix(argument, name+"=") {
			return true
		}
	}

	return false
}

func gh(arguments []string) error {
	logCall(arguments)
	state, err := load()

	if err != nil {
		return err
	}

	call := strings.Join(arguments, " ")

	if state.Fail != "" && strings.HasPrefix(call, state.Fail) {
		return exitStatus{1, "HTTP 401: Bad credentials (https://api.github.com/graphql)"}
	}

	if len(arguments) < 2 {
		return exitStatus{1, "played gh: what?"}
	}

	if repository := option(arguments, "-R"); repository != "" && repository != state.Repository {
		return exitStatus{1, "played gh: no repository " + repository}
	}

	switch arguments[0] + " " + arguments[1] {
	case "release list":
		return printJSON(state.Releases)
	case "run list":
		return printJSON(state.Runs)
	case "release view":
		release, index := find(state, arguments[2])

		if index < 0 {
			return exitStatus{1, "release not found"}
		}

		return printJSON(release)
	case "workflow run":
		tag := option(arguments, "--ref")
		sha, err := exec.Command("git", "-C", state.GitHub, "rev-parse", "refs/tags/"+tag+"^{commit}").Output()

		if err != nil {
			return exitStatus{1, "could not create workflow dispatch event: HTTP 422: No ref found for: " + tag}
		}

		state.NextRunID++
		state.Runs = append([]Run{{
			DatabaseID: state.NextRunID, HeadBranch: tag, HeadSha: strings.TrimSpace(string(sha)), Status: "completed", Conclusion: "success",
			CreatedAt: time.Now().UTC(), URL: fmt.Sprintf("https://github.com/%s/actions/runs/%d", state.Repository, state.NextRunID), Event: "workflow_dispatch",
		}}, state.Runs...)
		version := strings.TrimPrefix(tag, "v")
		release := Release{TagName: tag, Name: "Zutto " + version, IsPrerelease: true, PublishedAt: time.Now().UTC(),
			Body: "Built from " + strings.TrimSpace(string(sha)) + " by [this run](https://github.com/" + state.Repository + "/actions/runs/" + strconv.FormatInt(state.NextRunID, 10) + ").\n"}

		if info, err := os.Stat(filepath.Join(state.Zips, "Zutto-"+version+".zip")); err == nil {
			release.Assets = append(release.Assets, Asset{Name: "Zutto-" + version + ".zip", Size: info.Size(), URL: "https://github.com/" + state.Repository + "/releases/download/" + tag + "/Zutto-" + version + ".zip"})
		}

		release.Assets = append(release.Assets, Asset{Name: "SHA256SUMS", Size: 1})
		state.Releases = append([]Release{release}, state.Releases...)

		return save(state)
	case "release edit":
		release, index := find(state, arguments[2])

		if index < 0 {
			return exitStatus{1, "release not found"}
		}

		if value := option(arguments, "--prerelease"); has(arguments, "--prerelease") {
			release.IsPrerelease = value != "false"
		}

		if has(arguments, "--latest") {
			latest := option(arguments, "--latest") != "false"

			if latest {
				for i := range state.Releases {
					state.Releases[i].IsLatest = false
				}
			}

			release.IsLatest = latest
		}

		if file := option(arguments, "--notes-file"); file != "" {
			data, err := os.ReadFile(file)

			if err != nil {
				return err
			}

			release.Body = string(data)
		}

		state.Releases[index] = release

		return save(state)
	case "release download":
		_, index := find(state, arguments[2])

		if index < 0 {
			return exitStatus{1, "release not found"}
		}

		time.Sleep(time.Duration(state.Slow) * time.Second)
		name, folder := option(arguments, "-p"), option(arguments, "-D")
		data, err := os.ReadFile(filepath.Join(state.Zips, name))

		if err != nil {
			return exitStatus{1, "no assets match the file pattern"}
		}

		os.MkdirAll(folder, 0o755)

		return os.WriteFile(filepath.Join(folder, name), data, 0o644)
	case "attestation verify":
		if state.Attestation != "pass" {
			return exitStatus{1, state.Attestation}
		}

		fmt.Println("Loaded digest sha256:… for file://" + arguments[2])

		return nil
	}

	return exitStatus{1, "played gh does not play " + call}
}

func find(state State, tag string) (Release, int) {
	for index, release := range state.Releases {
		if release.TagName == tag {
			return release, index
		}
	}

	return Release{}, -1
}

func printJSON(value any) error {
	data, err := json.Marshal(value)

	if err != nil {
		return err
	}

	fmt.Println(string(data))

	return nil
}

// ditto -x -k <zip> <folder>
func ditto(arguments []string) error {
	if len(arguments) != 4 || arguments[0] != "-x" || arguments[1] != "-k" {
		return exitStatus{1, "played ditto takes -x -k <zip> <folder>"}
	}

	reader, err := zip.OpenReader(arguments[2])

	if err != nil {
		return exitStatus{1, "ditto: Couldn't read PKZip signature"}
	}

	defer reader.Close()

	for _, file := range reader.File {
		path := filepath.Join(arguments[3], file.Name)

		if !strings.HasPrefix(path, filepath.Clean(arguments[3])+string(os.PathSeparator)) {
			return exitStatus{1, "ditto: a path outside the folder"}
		}

		if file.FileInfo().IsDir() {
			os.MkdirAll(path, 0o755)

			continue
		}

		os.MkdirAll(filepath.Dir(path), 0o755)
		in, err := file.Open()

		if err != nil {
			return err
		}

		data, err := io.ReadAll(in)
		in.Close()

		if err != nil {
			return err
		}

		if err := os.WriteFile(path, data, 0o644); err != nil {
			return err
		}
	}

	return nil
}

// codesign --verify … <app> passes unless the app has Contents/TAMPERED; codesign
// -dv <app> says the team, or "not set" when the app has Contents/ADHOC.
func codesign(arguments []string) error {
	app := arguments[len(arguments)-1]

	if _, err := os.Stat(filepath.Join(app, "Contents", "Info.plist")); err != nil {
		return exitStatus{1, app + ": code object is not signed at all"}
	}

	if has(arguments, "--verify") {
		if _, err := os.Stat(filepath.Join(app, "Contents", "TAMPERED")); err == nil {
			return exitStatus{1, app + ": a sealed resource is missing or invalid"}
		}

		return nil
	}

	team := "2QN8MRJ9Q8"

	if _, err := os.Stat(filepath.Join(app, "Contents", "ADHOC")); err == nil {
		team = "not set"
	}

	fmt.Fprintf(os.Stderr, "Executable=%s/Contents/MacOS/Zutto\nIdentifier=com.secfolder.Zutto\nTeamIdentifier=%s\n", app, team)

	return nil
}

// plutil -convert xml1 -o - <file> prints the file, an XML plist already.
func plutil(arguments []string) error {
	data, err := os.ReadFile(arguments[len(arguments)-1])

	if err != nil {
		return exitStatus{1, "file does not exist or is not readable"}
	}

	os.Stdout.Write(data)

	return nil
}

// The played Keychain is a file per account beside the state.
func keychainFile(account string) string {
	return filepath.Join(filepath.Dir(statePath()), "keychain-"+account+".txt")
}

func readSeed(path string) (ed25519.PrivateKey, error) {
	data, err := os.ReadFile(path)

	if err != nil {
		return nil, exitStatus{1, "Unable to read EdDSA private key data"}
	}

	seed, err := base64.StdEncoding.DecodeString(strings.TrimSpace(string(data)))

	if err != nil || len(seed) != ed25519.SeedSize {
		return nil, exitStatus{1, "Unable to read EdDSA private key data"}
	}

	return ed25519.NewKeyFromSeed(seed), nil
}

func key(arguments []string) (ed25519.PrivateKey, []string, error) {
	var rest []string
	var file, account string

	for index := 0; index < len(arguments); index++ {
		switch arguments[index] {
		case "--ed-key-file", "-f":
			index++
			file = arguments[index]
		case "--account":
			index++
			account = arguments[index]
		default:
			rest = append(rest, arguments[index])
		}
	}

	if file == "" {
		if account == "" {
			account = "ed25519"
		}

		file = keychainFile(account)

		if _, err := os.Stat(file); err != nil {
			return nil, nil, exitStatus{1, "ERROR! Signing key not found for account " + account + ". Please run generate_keys tool first or provide key with --ed-key-file <private_key_file>"}
		}
	}

	private, err := readSeed(file)

	return private, rest, err
}

const signWarning = "<!-- sparkle-sign-warning:\nIMPORTANT: This file was signed by Sparkle. Any modifications to this file requires re-signing this file with generate_appcast or sign_update! The signed signature will be embedded at the end of this file.\n-->"

// sign_update in Sparkle's layout: -p <archive> prints the signature; <feed.xml>
// is signed in place, with the warning first and the block last; --verify <feed>.
func signUpdate(arguments []string) error {
	private, rest, err := key(arguments)

	if err != nil {
		return err
	}

	printOnly, verify := false, false
	var path string

	for _, argument := range rest {
		switch argument {
		case "-p":
			printOnly = true
		case "--verify":
			verify = true
		default:
			path = argument
		}
	}

	data, err := os.ReadFile(path)

	if err != nil {
		return exitStatus{1, "Error: " + err.Error()}
	}

	isFeed := strings.HasSuffix(path, ".xml")

	switch {
	case verify && isFeed:
		content, signature, length := extract(data)

		if signature == nil || length != len(content) || !ed25519.Verify(private.Public().(ed25519.PublicKey), content, signature) {
			fmt.Println("Error: failed to pass signing verification.")

			return exitStatus{1, ""}
		}

		return nil
	case isFeed:
		content, _, _ := extract(data)

		if !bytes.Contains(content, []byte("<!-- sparkle-sign-warning:")) {
			declaration := bytes.Index(content, []byte("?>"))
			content = append(append(append([]byte{}, content[:declaration+2]...), []byte(signWarning)...), content[declaration+2:]...)
		}

		signature := base64.StdEncoding.EncodeToString(ed25519.Sign(private, content))
		block := fmt.Sprintf("<!-- sparkle-signatures:\nedSignature: %s\nlength: %d\n-->\n", signature, len(content))

		return os.WriteFile(path, append(content, []byte(block)...), 0o644)
	case printOnly:
		fmt.Println(base64.StdEncoding.EncodeToString(ed25519.Sign(private, data)))

		return nil
	}

	fmt.Printf("sparkle:edSignature=\"%s\" length=\"%d\"\n", base64.StdEncoding.EncodeToString(ed25519.Sign(private, data)), len(data))

	return nil
}

func extract(data []byte) ([]byte, []byte, int) {
	prefix := []byte("<!-- sparkle-signatures:\n")
	at := bytes.LastIndex(data, prefix)

	if at < 0 {
		return data, nil, 0
	}

	var signature []byte
	length := -1

	for _, line := range strings.Split(string(data[at+len(prefix):]), "\n") {
		if value, ok := strings.CutPrefix(line, "edSignature:"); ok {
			signature, _ = base64.StdEncoding.DecodeString(strings.TrimSpace(value))
		}

		if value, ok := strings.CutPrefix(line, "length:"); ok {
			length, _ = strconv.Atoi(strings.TrimSpace(value))
		}
	}

	return data[:at], signature, length
}

// generate_keys --account <a> -p prints the public half of the played Keychain's key.
func generateKeys(arguments []string) error {
	private, _, err := key(arguments)

	if err != nil {
		return err
	}

	fmt.Println(base64.StdEncoding.EncodeToString(private.Public().(ed25519.PublicKey)))

	return nil
}
