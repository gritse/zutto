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
// stage:  common -o ControlMaster=no -- <destination> sh -c '<staging>' hangar-image <extension>
// ```
//
// - The folder is `<temporary folder>/hangar-images-<uid>`: `TMPDIR`, else the
//   account's own temporary folder on a Mac (`getconf DARWIN_USER_TEMP_DIR`), else
//   `/tmp`. It is made 0700, and refused when it is a link or not the account's.
// - The file is `image-<date>-<time>-<pid>.<extension>`, 0600, made new
//   (`set -C`: one that is there already is not written over).
// - Files there older than a day are removed first, at each image.
// - It needs nothing on the machine but `sh`, `mkdir`, `find` and `cat`: not
//   Hangar's program, so a Mac with another Hangar's agent, and a Linux machine
//   with any `hangar-session`, take it alike. It is one line in single quotes,
//   with no quote, backslash or `!` in it, for whatever shell the account has.

nonisolated extension SSHCommandLine {
    /// The name of the folder of images, before the account's uid.
    static let imagesFolderPrefix = "hangar-images-"

    /// How many minutes an image is kept on the machine.
    static let imageLifetimeMinutes = 24 * 60

    /// What `sh` runs on the machine; `$1` is the image's extension.
    static let stagingScript = [
        "umask 077",
        "set -C",
        #"t=${TMPDIR:-}"#,
        #"[ -n "$t" ] || t=$(getconf DARWIN_USER_TEMP_DIR 2>/dev/null) || t="#,
        #"[ -n "$t" ] || t=/tmp"#,
        #"d=${t%/}/\#(imagesFolderPrefix)$(id -u)"#,
        #"mkdir -p "$d" 2>/dev/null"#,
        #"if [ -L "$d" ]; then echo "$d is a link" >&2; exit 73; fi"#,
        #"[ -d "$d" ] && [ -O "$d" ] || { echo "$d is not a folder of the account" >&2; exit 73; }"#,
        #"chmod 700 "$d" || exit 73"#,
        #"find "$d" -type f -name "image-*" -mmin +\#(imageLifetimeMinutes) -exec rm -f {} + 2>/dev/null"#,
        #"f=$d/image-$(date +%Y%m%d-%H%M%S)-$$.$1"#,
        #"cat > "$f" || exit 74"#,
        #"echo "$f""#,
    ].joined(separator: "; ")

    /// Keeps what `ssh` reads on its standard input on the machine as an image of
    /// this extension, which is one of `PastedImage.fileExtensions`, and prints its path.
    func stageImage(extension: String) -> [String] {
        common + alive + ["-o", "ControlMaster=no", "--", destination.text, "sh -c \(Self.stagingScript.shellQuoted) hangar-image \(`extension`)"]
    }

    /// The path the machine printed for the image it kept.
    static func stagedPath(from run: ProcessRun) -> Result<String, ImageStagingError> {
        let printed = String(decoding: run.output, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)

        guard run.status == EXIT_SUCCESS else {
            let said = String(decoding: run.errors, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            let line = said.split(whereSeparator: \.isNewline).last.map(String.init) ?? "status \(run.status)"

            return .failure(.failed(reason: line))
        }

        guard printed.hasPrefix("/"), !printed.contains(where: \.isNewline) else {
            return .failure(.failed(reason: "the machine did not say where it kept the image"))
        }

        return .success(printed)
    }
}
