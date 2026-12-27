//
//  FileStaging.swift
//  Zutto
//

import Foundation

/// The lines that keep a file on a machine, for a program there that is handed its
/// path, and remove it again: an image pasted into a tab, as herdr does it, or
/// whatever the person attached to a message on the phone. Whoever runs one sends the
/// file on its standard input and reads the path it prints.
///
/// ```
/// keep:    sh -c '<script>' zutto-image <extension> <bytes> <token> [file]
/// remove:  rm -f -- '<path>' …
/// ```
///
/// - The folder is under a parent that only the account owns, never a shared `/tmp`:
///   `TMPDIR` when it is an absolute folder of the account's; else on a Mac the
///   account's own temporary folder (`getconf DARWIN_USER_TEMP_DIR`); else
///   `XDG_RUNTIME_DIR` when it is an absolute folder of the account's; else
///   `~/.cache/zutto`. It is `zutto-images` in the first three, `images` in the last.
/// - The line goes into the folder once (`cd -P`) and refuses it when it is not where
///   it was asked for (a link) or not the account's; then it names files relative to it.
/// - The folder is made 0700, the file `image-<date>-<time>-<token>.<extension>`, or
///   `file-…` for one that is no image, 0600 and new (`set -C`): a file of that name
///   there already is left alone (75).
/// - It reads as many bytes as it was told and no more, so it prints the path without
///   its input having to end: the phone has no way to end a program's input and still
///   hear it.
/// - A file that did not get every byte (`head` failed, or the upload was cut short) is
///   removed, and so is one whose upload is ended by a signal: nothing is left after a
///   failure.
/// - Files there older than a day are removed first, at each file.
/// - It needs nothing on the machine but `sh`, `mkdir`, `find`, `head` and `wc`: not
///   Zutto's program, so a Mac with another Zutto's agent, and a Linux machine
///   with any `zutto-session`, take it alike. It is one line in single quotes,
///   with no quote, backslash or `!` in it, for whatever shell the account has.
public nonisolated enum FileStaging {
    /// What is kept.
    public enum Kind: Equatable, Sendable {
        case image

        /// Any other file. What of its name can be said in a path without quotes is
        /// in the name of the copy, as a program and a person tell it by that.
        case file(name: String)
    }

    /// The kinds of file that are images, by their extension in lowercase: those
    /// Claude Code attaches from a pasted path.
    public static let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "gif", "webp"]

    /// How many minutes a file is kept on the machine.
    public static let lifetimeMinutes = 24 * 60

    /// What `sh` runs on the machine: `$1` is the file's extension, `$2` how many
    /// bytes it has, `$3` a token that makes its name unique, `$4` what its name
    /// begins with, `image` when it is not said.
    public static let script = [
        "umask 077",
        "set -C",
        "p=",
        #"t=${TMPDIR:-}"#,
        #"case $t in /*) [ -d "$t" ] && [ -O "$t" ] && p=$t ;; esac"#,
        #"[ -n "$p" ] || p=$(getconf DARWIN_USER_TEMP_DIR 2>/dev/null) || p="#,
        #"case $p in /*) ;; *) p= ;; esac"#,
        #"x=${XDG_RUNTIME_DIR:-}"#,
        #"if [ -z "$p" ]; then case $x in /*) [ -d "$x" ] && [ -O "$x" ] && p=$x ;; esac; fi"#,
        "n=zutto-images",
        #"if [ -z "$p" ]; then p=$HOME/.cache/zutto; n=images; mkdir -p "$p" || exit 73; fi"#,
        #"P=$(cd -P "$p" && pwd -P) || exit 73"#,
        #"[ -O "$P" ] || { echo "$P is not a folder of the account" >&2; exit 73; }"#,
        #"mkdir -p -- "$P/$n" 2>/dev/null"#,
        #"cd -P "$P/$n" || { echo "$P/$n cannot be entered" >&2; exit 73; }"#,
        #"[ "$(pwd -P)" = "$P/$n" ] || { echo "$P/$n is a link" >&2; exit 73; }"#,
        #"[ -O . ] || { echo "$P/$n is not a folder of the account" >&2; exit 73; }"#,
        "chmod 700 . || exit 73",
        #"for k in image file; do find . -type f -name "$k-*" -mmin +\#(lifetimeMinutes) -exec rm -f {} + 2>/dev/null; done"#,
        #"f=${4:-image}-$(date +%Y%m%d-%H%M%S)-$3.$1"#,
        #"(: > "$f") 2>/dev/null || { echo "$P/$n/$f is there already" >&2; exit 75; }"#,
        #"trap "rm -f -- $f; exit 74" HUP INT TERM PIPE"#,
        #"[ "$2" -eq 0 ] || head -c "$2" >> "$f" || { rm -f -- "$f"; exit 74; }"#,
        #"s=$(wc -c < "$f"); s=$((s))"#,
        #"[ "$s" -eq "$2" ] || { rm -f -- "$f"; echo "only $s of $2 bytes arrived" >&2; exit 74; }"#,
        #"echo "$P/$n/$f""#,
    ].joined(separator: "; ")

    /// The line that keeps what it reads on its standard input as a file of so many
    /// bytes, and prints its path.
    ///
    /// - Parameters:
    ///   - extension: The file's extension; for an image one of `imageExtensions`.
    ///   - token: Lowercase letters and digits, which make its name unique.
    public static func keep(_ kind: Kind, extension: String, bytes: Int, token: String) -> String {
        precondition(!token.isEmpty && token.allSatisfy { $0.isASCII && ($0.isLowercase || $0.isNumber) }, "not a token: \(token)")
        precondition(bytes >= 0)

        let begin = "sh -c \(script.shellQuoted) zutto-image"

        switch kind {
        case .image:
            precondition(imageExtensions.contains(`extension`), "not an image's extension: \(`extension`)")

            return "\(begin) \(`extension`) \(bytes) \(token)"

        case .file(let name):
            let word = plain(name, most: 40)
            let suffix = plain(`extension`, most: 16)

            return "\(begin) \(suffix.isEmpty ? "bin" : suffix) \(bytes) \(word.isEmpty ? token : word + "-" + token) file"
        }
    }

    /// The line that removes files this one kept, by the paths it printed.
    public static func remove(_ paths: [String]) -> String {
        (["rm", "-f", "--"] + paths.map(\.shellQuoted)).joined(separator: " ")
    }

    /// The path in what the machine printed, which is its last line: a login message
    /// before it is not the path. `nil` when that is no absolute path, or has a control
    /// character, which could do something in a terminal.
    public static func path(in printed: String) -> String? {
        let last = printed.split(whereSeparator: \.isNewline).last.map(String.init) ?? ""

        guard last.hasPrefix("/"), !last.unicodeScalars.contains(where: { $0.value < 0x20 || $0.value == 0x7F }) else {
            return nil
        }

        return last
    }

    /// A text as lowercase letters, digits and single dashes, in Latin letters.
    private static func plain(_ text: String, most length: Int) -> String {
        let latin = text.applyingTransform(.toLatin, reverse: false)?.applyingTransform(.stripDiacritics, reverse: false) ?? text
        var plain = ""

        for character in latin.lowercased() {
            if character.isASCII, character.isLetter || character.isNumber {
                plain.append(character)
            } else if !plain.isEmpty, plain.last != "-" {
                plain.append("-")
            }
        }

        return String(plain.prefix(length)).trimmingCharacters(in: CharacterSet(charactersIn: "-"))
    }
}
