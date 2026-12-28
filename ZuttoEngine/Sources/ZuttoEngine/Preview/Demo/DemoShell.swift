//
//  DemoShell.swift
//  ZuttoEngine
//

internal import Foundation

/// The shell of a tab in the demo. It answers a few commands, and says of any other that the
/// demo does not have it: nothing is run.
final class DemoShell: PlayedProgram {
    /// Whom and where it says it is.
    nonisolated struct Place {
        let machine: String
        let user: String
        let home: String
        let directory: String

        /// The folder, as a prompt says it.
        var short: String {
            directory.hasPrefix(home) ? "~" + directory.dropFirst(home.count) : directory
        }
    }

    var onChange: () -> Void = {}

    private let place: Place
    private let now: () -> Date

    /// Called when the program in front of it was ended.
    private let onInterrupt: () -> Void

    private var rows: [DemoRow]
    private var isRunning: Bool
    private var line = DemoLine()

    /// - Parameters:
    ///   - rows: What was written before.
    ///   - isRunning: Whether a program is in front, which wrote the last of it.
    init(at place: Place, rows: [DemoRow], isRunning: Bool = false, now: @escaping () -> Date = Date.init, onInterrupt: @escaping () -> Void = {}) {
        self.place = place
        self.rows = isRunning ? rows : rows + [DemoRow("This shell is part of the demo. Try help.", "2")]
        self.isRunning = isRunning
        self.now = now
        self.onInterrupt = onInterrupt
    }

    func type(_ bytes: ArraySlice<UInt8>) {
        for entry in line.type(bytes) {
            switch entry {
            case .interrupt where isRunning:
                isRunning = false
                rows.append("^C")
                onInterrupt()

            case .interrupt:
                rows.append(prompt + DemoRow(line.text + "^C"))

            // The program in front reads nothing, which would look as if the tab did not work.
            case .line(let text) where isRunning:
                rows += [DemoRow(text), DemoRow("This program takes no input. Control-C ends it.", "2")]

            case .line(let text):
                rows.append(prompt + DemoRow(text))
                rows += answer(to: text)
            }
        }

        rows = rows.suffix(Self.kept)
    }

    func drawn(cols: Int, rows count: Int) -> [UInt8] {
        DemoRow.screen(rows + [(isRunning ? "" : prompt) + DemoRow(line.text)])
    }

    /// How many rows it keeps.
    private static let kept = 500

    private var prompt: DemoRow {
        DemoRow("\(place.user)@\(place.machine)", "1;32") + ":" + DemoRow(place.short, "1;34") + " $ "
    }

    // MARK: What it answers

    private func answer(to line: String) -> [DemoRow] {
        let words = line.split(whereSeparator: \.isWhitespace).map(String.init)
        let folder = DemoFolder(place.directory)

        switch words {
        case []:
            return []

        case ["help"]:
            return [
                "This shell runs nothing. It answers:",
                "  help        what it answers",
                "  ls          the files in this folder",
                "  pwd         where this folder is",
                "  date        the date and the time",
                "  git status  what was changed in this folder",
            ]

        case ["ls"]:
            return [folder.listing]

        case ["pwd"]:
            return [DemoRow(place.directory)]

        case ["date"]:
            return [DemoRow(Self.date(now()))]

        case ["git", "status"]:
            return folder.status

        default:
            return [DemoRow("\(line.trimmingCharacters(in: .whitespaces)): not part of the demo. Try help.")]
        }
    }

    /// As `date` writes it.
    private static func date(_ date: Date) -> String {
        let format = DateFormatter()

        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "EEE MMM d HH:mm:ss zzz yyyy"

        return format.string(from: date)
    }
}
