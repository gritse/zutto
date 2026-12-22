//
//  ShortcutsPaneView.swift
//  Zutto
//

import SwiftUI

/// The Shortcuts tab: the keys of every command, each recorded by pressing them, and the
/// lines of the config the window only shows.
struct ShortcutsPaneView: View {
    @Bindable var store: WorkspacesStore

    var body: some View {
        let table = ShortcutsTable(config: store.config)

        VStack(alignment: .leading) {
            List {
                ForEach(ShortcutsTable.sections) { section in
                    Section {
                        ForEach(section.commands, id: \.self) { command in
                            ShortcutRow(
                                title: command.title,
                                stroke: table.keybindings[command],
                                isChanged: table.isChanged(command),
                                record: { store.send(.settings(.keysRecorded($0, for: command))) },
                                reset: { store.send(.settings(.keysRecorded(ShortcutsTable.defaultKeys(of: command), for: command))) }
                            )
                        }
                    } header: {
                        Text(section.title)
                    }
                }

                KeybindLines(title: "Keys that type text, from the config", lines: table.textLines)
                KeybindLines(title: "Lines of the config Zutto cannot read", lines: table.unreadableLines)
            }
            .frame(height: 440)
            .border(.separator)

            Text("Click a field and press the keys, with Command, Control or Option. Delete takes them away, Escape leaves them.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .modifier(KeyTakeoverAlert(takeover: $store.settingsKeyTakeover) { store.send(.settings(.takeoverAccepted($0))) })
    }
}

#Preview {
    ShortcutsPaneView(store: .preview())
}
