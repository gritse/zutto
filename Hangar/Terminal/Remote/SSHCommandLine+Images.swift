//
//  SSHCommandLine+Images.swift
//  Hangar
//

import Foundation
import HangarRelay

// What keeps an image pasted into a tab on another machine there, a Mac in the list or
// a Linux machine alike, as herdr does: `ssh` over the shared connection runs `sh` with
// the line below, which reads the image on its standard input into a new file of a
// folder only the account can read, and prints the file's path.
//
// ```
// stage:   common -o ControlMaster=no -- <destination> sh -c '<staging>' hangar-image <extension> <bytes> <token>
// remove:  common -o ControlMaster=no -- <destination> rm -f -- '<path>' …
// ```
//
// - The folder is under a parent that only the account owns, never a shared `/tmp`:
//   `TMPDIR` when it is an absolute folder of the account's; else on a Mac the
//   account's own temporary folder (`getconf DARWIN_USER_TEMP_DIR`); else
//   `XDG_RUNTIME_DIR` when it is an absolute folder of the account's; else
//   `~/.cache/hangar`. It is `hangar-images` in the first three, `images` in the last.
// - The line goes into the folder once (`cd -P`) and refuses it when it is not where
//   it was asked for (a link) or not the account's; then it names files relative to it.
// - The folder is made 0700, the file `image-<date>-<time>-<token>.<extension>` 0600
//   and new (`set -C`): a file of that name there already is left alone (75).
// - A file that did not get every byte (`cat` failed, or the upload was cut short) is
//   removed, and so is one whose upload is ended by a signal: nothing is left after a
//   failure.
// - Files there older than a day are removed first, at each image.
// - It needs nothing on the machine but `sh`, `mkdir`, `find`, `cat` and `wc`: not
//   Hangar's program, so a Mac with another Hangar's agent, and a Linux machine
//   with any `hangar-session`, take it alike. It is one line in single quotes,
//   with no quote, backslash or `!` in it, for whatever shell the account has.

nonisolated extension SSHCommandLine {
    /// How many minutes an image is kept on the machine.
    static let imageLifetimeMinutes = 24 * 60

    /// What `sh` runs on the machine: `$1` is the image's extension, `$2` how many
    /// bytes it has, `$3` a token of letters and digits that makes its name unique.
    static let stagingScript = [
        "umask 077",
        "set -C",
        "p=",
        #"t=${TMPDIR:-}"#,
        #"case $t in /*) [ -d "$t" ] && [ -O "$t" ] && p=$t ;; esac"#,
        #"[ -n "$p" ] || p=$(getconf DARWIN_USER_TEMP_DIR 2>/dev/null) || p="#,
        #"case $p in /*) ;; *) p= ;; esac"#,
        #"x=${XDG_RUNTIME_DIR:-}"#,
        #"if [ -z "$p" ]; then case $x in /*) [ -d "$x" ] && [ -O "$x" ] && p=$x ;; esac; fi"#,
        "n=hangar-images",
        #"if [ -z "$p" ]; then p=$HOME/.cache/hangar; n=images; mkdir -p "$p" || exit 73; fi"#,
        #"P=$(cd -P "$p" && pwd -P) || exit 73"#,
        #"[ -O "$P" ] || { echo "$P is not a folder of the account" >&2; exit 73; }"#,
        #"mkdir -p -- "$P/$n" 2>/dev/null"#,
        #"cd -P "$P/$n" || { echo "$P/$n cannot be entered" >&2; exit 73; }"#,
        #"[ "$(pwd -P)" = "$P/$n" ] || { echo "$P/$n is a link" >&2; exit 73; }"#,
        #"[ -O . ] || { echo "$P/$n is not a folder of the account" >&2; exit 73; }"#,
        "chmod 700 . || exit 73",
        #"find . -type f -name "image-*" -mmin +\#(imageLifetimeMinutes) -exec rm -f {} + 2>/dev/null"#,
        #"f=image-$(date +%Y%m%d-%H%M%S)-$3.$1"#,
        #"(: > "$f") 2>/dev/null || { echo "$P/$n/$f is there already" >&2; exit 75; }"#,
        #"trap "rm -f -- $f; exit 74" HUP INT TERM PIPE"#,
        #"cat >> "$f" || { rm -f -- "$f"; exit 74; }"#,
        #"s=$(wc -c < "$f"); s=$((s))"#,
        #"[ "$s" -eq "$2" ] || { rm -f -- "$f"; echo "only $s of $2 bytes arrived" >&2; exit 74; }"#,
        #"echo "$P/$n/$f""#,
    ].joined(separator: "; ")

    /// Keeps what `ssh` reads on its standard input on the machine as an image of
    /// this extension, one of `PastedImage.fileExtensions`, of so many bytes, and
    /// prints its path.
    ///
    /// - Parameter token: Lowercase letters and digits, which make its name unique.
    func stageImage(extension: String, bytes: Int, token: String) -> [String] {
        precondition(PastedImage.fileExtensions.contains(`extension`), "not an image's extension: \(`extension`)")
        precondition(!token.isEmpty && token.allSatisfy { $0.isASCII && ($0.isLowercase || $0.isNumber) }, "not a token: \(token)")
        precondition(bytes >= 0)

        return common + alive + ["-o", "ControlMaster=no", "--", destination.text, "sh -c \(Self.stagingScript.shellQuoted) hangar-image \(`extension`) \(bytes) \(token)"]
    }

    /// Removes images this line kept on the machine, by the paths it printed.
    func removeImages(_ paths: [String]) -> [String] {
        common + alive + ["-o", "ControlMaster=no", "--", destination.text, (["rm", "-f", "--"] + paths.map(\.shellQuoted)).joined(separator: " ")]
    }

    /// The path the machine printed last for the image it kept: an absolute path
    /// without control characters. A login message before it is not the path.
    static func stagedPath(from run: ProcessRun) -> Result<String, ImageStagingError> {
        guard run.status == EXIT_SUCCESS else {
            let said = String(decoding: run.errors, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            let line = said.split(whereSeparator: \.isNewline).last.map(String.init) ?? "status \(run.status)"

            return .failure(.failed(reason: line))
        }

        let printed = String(decoding: run.output, as: UTF8.self)
        let last = printed.split(whereSeparator: \.isNewline).last.map(String.init) ?? ""

        guard last.hasPrefix("/"), !last.unicodeScalars.contains(where: { $0.value < 0x20 || $0.value == 0x7F }) else {
            return .failure(.failed(reason: "the machine did not say where it kept the image"))
        }

        return .success(last)
    }
}
