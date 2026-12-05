//
//  RelayPainter+Status.swift
//  Hangar
//

import Foundation
import SwiftTerm

// What a paint carries of what the terminal learned from the output, and a window's
// terminal has to know too: the title, where the shell is, and what programs report.

nonisolated extension RelayPainter {
    /// The title, the shell's directory, which a view resolves the paths it finds
    /// against, and one report with the status protocol, OSC 7501, for each record,
    /// the oldest first, as they came.
    var status: String {
        let (directory, records) = terminal.terminalLock.withLock {
            (terminal.hostCurrentDirectory, terminal.programStatusRecords)
        }

        var text = ""

        if let title = host.title {
            text += "\u{1B}]2;\(title)\u{07}"
        }

        if let directory {
            text += "\u{1B}]7;\(directory)\u{07}"
        }

        for record in records {
            text += "\u{1B}]7501;\(Self.report(of: record))\u{07}"
        }

        return text
    }

    /// A record as a program reports it: `key=value` pairs with colons between. The
    /// title and the message are base64.
    private static func report(of record: TerminalProgramStatus) -> String {
        var fields = ["state=\(record.state.rawValue)"]

        if !record.id.isEmpty {
            fields.append("id=\(record.id)")
        }

        if let kind = record.kind {
            fields.append("kind=\(kind.rawValue)")
        }

        if let progress = record.progress {
            fields.append("progress=\(progress)")
        }

        if let app = record.app {
            fields.append("app=\(app)")
        }

        if let title = record.title {
            fields.append("title=\(Data(title.utf8).base64EncodedString())")
        }

        if let message = record.message {
            fields.append("msg=\(Data(message.utf8).base64EncodedString())")
        }

        return fields.joined(separator: ":")
    }
}
