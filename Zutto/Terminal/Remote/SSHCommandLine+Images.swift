//
//  SSHCommandLine+Images.swift
//  Zutto
//

import Foundation
import ZuttoRelay

// What keeps an image pasted into a tab on another machine there, a Mac in the list or
// a Linux machine alike, as herdr does: `ssh` over the shared connection runs the line
// `FileStaging.keep`, which reads the image on its standard input into a new file of a
// folder only the account can read, and prints the file's path. The app for iOS runs the
// same line.
//
// ```
// stage:   common -o ControlMaster=no -- <destination> <FileStaging.keep>
// remove:  common -o ControlMaster=no -- <destination> <FileStaging.remove>
// ```

nonisolated extension SSHCommandLine {
    /// Keeps what `ssh` reads on its standard input on the machine as an image of
    /// this extension, one of `PastedImage.fileExtensions`, of so many bytes, and
    /// prints its path.
    ///
    /// - Parameter token: Lowercase letters and digits, which make its name unique.
    func stageImage(extension: String, bytes: Int, token: String) -> [String] {
        common + alive + ["-o", "ControlMaster=no", "--", destination.text, FileStaging.keep(.image, extension: `extension`, bytes: bytes, token: token)]
    }

    /// Removes images this line kept on the machine, by the paths it printed.
    func removeImages(_ paths: [String]) -> [String] {
        common + alive + ["-o", "ControlMaster=no", "--", destination.text, FileStaging.remove(paths)]
    }

    /// The path the machine printed last for the image it kept: an absolute path
    /// without control characters. A login message before it is not the path.
    static func stagedPath(from run: ProcessRun) -> Result<String, ImageStagingError> {
        guard run.status == EXIT_SUCCESS else {
            let said = String(decoding: run.errors, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            let line = said.split(whereSeparator: \.isNewline).last.map(String.init) ?? "status \(run.status)"

            return .failure(.failed(reason: line))
        }

        guard let path = FileStaging.path(in: String(decoding: run.output, as: UTF8.self)) else {
            return .failure(.failed(reason: "the machine did not say where it kept the image"))
        }

        return .success(path)
    }
}
