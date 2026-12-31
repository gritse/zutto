//
//  LogLine.swift
//  Zutto
//

#if DEBUG

import Foundation
import ZuttoEngine

/// A line of a machine's log as it is shown: `2026-12-31 22:31:04.120 +0100  tab 8F3A0C52 …`. The
/// day stands over its lines, and a tab the app knows has its name behind its id. A line of
/// another form is shown as it is.
nonisolated struct LogLine: Equatable, Identifiable {
    /// The lines of one day, or those from the first that says none on.
    struct Day: Equatable, Identifiable {
        let id: Int
        let date: String?
        var lines: [LogLine]
    }

    /// Its place in the log.
    let id: Int
    let date: String?
    let time: String?
    let text: String

    init(_ line: String, at place: Int, tabs: [String: String] = [:]) {
        id = place

        guard let match = line.wholeMatch(of: /(\d{4}-\d{2}-\d{2}) (\d{2}:\d{2}:\d{2})\.\d{3} [+-]\d{4}  (.*)/) else {
            date = nil
            time = nil
            text = line

            return
        }

        date = String(match.1)
        time = String(match.2)
        text = Self.named(String(match.3), tabs: tabs)
    }

    private static func named(_ text: String, tabs: [String: String]) -> String {
        text.replacing(/tab ([0-9A-F]{8})\b/) { match in
            tabs[String(match.1)].map { "\(match.0) “\($0)”" } ?? String(match.0)
        }
    }

    /// What a log says of a tab: the first letters of its id there, which is the part of this one
    /// behind the machine's.
    static func short(_ tab: WorkspaceTab.ID) -> String {
        String(tab.rawValue.split(separator: "/").last?.prefix(8) ?? "").uppercased()
    }

    static func days(of lines: [String], tabs: [String: String]) -> [Day] {
        var days: [Day] = []

        for (place, text) in lines.enumerated() {
            let line = LogLine(text, at: place, tabs: tabs)

            if let last = days.last, line.date == nil || last.date == line.date {
                days[days.count - 1].lines.append(line)
            } else {
                days.append(Day(id: place, date: line.date, lines: [line]))
            }
        }

        return days
    }
}

#endif
