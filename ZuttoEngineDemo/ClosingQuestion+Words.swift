//
//  ClosingQuestion+Words.swift
//  ZuttoEngineDemo
//

import ZuttoEngine

extension ClosingQuestion {
    /// What closing ends, as lines: each tab with what runs in it, and the
    /// workspace that goes with them.
    var words: String {
        var lines = tabs.map { "\($0.label): \($0.running.words)" }

        if let workspace {
            lines.append("and the workspace \(workspace.label), if it is empty then")
        }

        return lines.joined(separator: "\n")
    }
}
