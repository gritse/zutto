//
//  Picture.swift
//  ZuttoEngineTests
//

import Foundation
@testable import ZuttoEngine

/// Everything a screen can read of a store, as lines of text: what a made-up store
/// shows is compared by it, and a line that differs says what changed.
///
/// A moment is said only as there or not, as it is another one in every run, and
/// this phone's key only by its kind of standing, as a made-up store makes a key
/// anew each time.
@MainActor
func picture(of store: ZuttoStore) -> [String] {
    var lines = [
        "storage \(store.storage)",
        "key \(keyWord(store.phoneKey))",
        "counts \(counts(store.counts))",
        "news " + store.tabsWithNews.map { "\($0.label)=\(word($0.signal))" }.joined(separator: ", "),
        "failed " + (store.failedChanges?.changes.map { "\($0.what) \($0.label ?? "-") \($0.why)" }.joined(separator: "; ") ?? "nothing"),
    ]

    for machine in store.machines {
        lines.append(
            "machine \(machine.name) \(machine.user)@\(machine.host):\(machine.port) \(machine.system)"
                + " | \(machine.standing)"
                + " | key \(machine.hostKey?.fingerprint ?? "none") asks \(machine.hostKeyQuestion?.shown.fingerprint ?? "nothing") changed \(machine.changedHostKey?.fingerprint ?? "no")"
                + " | \(counts(machine.counts)) takes \(machine.takesChanges) agent \(machine.agentVersion ?? "-") logout \(machine.endsAtLogout)"
                + " | workspaces \(machine.workspaces.map { String($0.count) } ?? "unknown")"
        )

        if let items = machine.items {
            lines += pictured(items, indent: "  ")
        } else {
            lines.append("  no list yet")
        }
    }

    return lines
}

@MainActor
private func pictured(_ items: [ListItem], indent: String) -> [String] {
    items.flatMap { item -> [String] in
        switch item {
        case .folder(let folder):
            return ["\(indent)folder \(folder.name) \(word(folder.signal)) \(counts(folder.counts))"] + pictured(folder.items, indent: indent + "  ")

        case .workspace(let workspace):
            let line = "\(indent)workspace \(workspace.label) name \(workspace.name ?? "-") icon \(workspace.icon ?? "-")"
                + " color \(workspace.color.map { "\($0)" } ?? "-") \(word(workspace.signal)) \(counts(workspace.counts))"
                + " claude \(workspace.runsClaudeCode) takes \(workspace.takesChanges)"

            return [line] + workspace.tabs.map { tab in
                "\(indent)  tab \(tab.label) name \(tab.name ?? "-") in \(tab.directory ?? "-") \(word(tab.signal))"
                    + " since \(tab.signalSince == nil ? "unknown" : "known") claude \(tab.runsClaudeCode)"
                    + " \(tab.phase) \(tab.running) takes \(tab.takesChanges)"
            }
        }
    }
}

private func word(_ signal: TabSignal?) -> String {
    signal.map { "\($0)" } ?? "quiet"
}

private func counts(_ counts: TabCounts) -> String {
    "\(counts.tabs) tabs " + TabSignal.allCases.map { "\(counts[$0])" }.joined(separator: "/")
}

private func keyWord(_ key: PhoneKey) -> String {
    switch key {
    case .making: "making"
    case .ready: "ready"
    case .unusable: "unusable"
    }
}

/// The lines of one picture that another does not have, each said as before and
/// after.
func difference(from before: [String], to after: [String]) -> [String] {
    let gone = before.filter { !after.contains($0) }.map { "- " + $0 }
    let new = after.filter { !before.contains($0) }.map { "+ " + $0 }

    return gone + new
}
