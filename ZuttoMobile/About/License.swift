//
//  License.swift
//  Zutto
//

import Foundation

/// The license of something that others made and that is in this app: a file `license-<name>.txt`
/// for each, with its notice behind it where it has one. `check.sh` wants one for every package.
struct License: Identifiable, Hashable {
    let name: String
    let file: URL

    var id: String {
        name
    }

    /// Its text without the line breaks a wide page had; `nil` when it cannot be read.
    var text: String? {
        (try? String(contentsOf: file, encoding: .utf8)).map(Self.unwrapped)
    }

    static let all = files(in: .main)

    private static let prefix = "license-"

    static func files(in bundle: Bundle) -> [License] {
        (bundle.urls(forResourcesWithExtension: "txt", subdirectory: nil) ?? [])
            .filter { $0.lastPathComponent.hasPrefix(prefix) }
            .map { License(name: String($0.deletingPathExtension().lastPathComponent.dropFirst(prefix.count)), file: $0) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Joins the lines of each paragraph. They were broken at some eighty characters, and a phone
    /// would break them again.
    static func unwrapped(_ text: String) -> String {
        var lines: [String] = []
        var endedFull = false

        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = line.trimmingCharacters(in: .whitespaces)

            if endedFull, isContinuation(line) {
                lines[lines.count - 1] += " " + line
            } else {
                lines.append(line)
            }

            endedFull = line.count >= 50
        }

        return lines.joined(separator: "\n").trimmingCharacters(in: .newlines)
    }

    /// Whether a line may go on with the sentence before it: not a gap, a rule, a point of a list or
    /// the next name.
    private static func isContinuation(_ line: String) -> Bool {
        guard let first = line.first else {
            return false
        }

        return !line.hasPrefix("Copyright") && !"*-=".contains(first)
    }
}
