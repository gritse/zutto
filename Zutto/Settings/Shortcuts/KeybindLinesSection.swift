//
//  KeybindLinesSection.swift
//  Zutto
//

import SwiftUI

/// Some `keybind` lines of the config under a title, as they are written, to be changed
/// there. Nothing without a line.
struct KeybindLinesSection: View {
    let title: LocalizedStringResource
    let lines: [ShortcutsTable.Line]

    var body: some View {
        if !lines.isEmpty {
            Section {
                ForEach(lines) { line in
                    Text(line.text)
                        .monospaced()
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text(title)
            }
        }
    }
}

#Preview {
    List {
        KeybindLinesSection(title: "Keys that type text", lines: ShortcutsTable.Line.lines(["cmd+e=text:echo"], group: "text"))
    }
}
