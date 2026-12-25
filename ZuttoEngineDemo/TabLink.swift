//
//  TabLink.swift
//  ZuttoEngineDemo
//

import SwiftUI
import ZuttoEngine

/// A tab in a list, which leads to its page. It reads the tab's object, so a changed
/// dot or title draws this row again and no other; the row itself takes plain values.
struct TabLink: View {
    let tab: WorkspaceTab

    var body: some View {
        NavigationLink(value: Route.tab(tab.id)) {
            TabRow(label: tab.label, signal: tab.signal, since: tab.signalSince, runsClaudeCode: tab.runsClaudeCode)
        }
    }
}
