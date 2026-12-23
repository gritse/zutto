//
//  SettingsPaneView.swift
//  Zutto
//

import SwiftUI

/// The content of one tab of the settings window.
struct SettingsPaneView: View {
    let store: WorkspacesStore
    let pane: SettingsPane

    private static let width: CGFloat = 680

    var body: some View {
        Group {
            switch pane.content {
            case .rows(let groups): SettingsRowsView(store: store, groups: groups)
            case .shortcuts: ShortcutsPaneView(store: store)
            case .machines: MachinesPaneView(store: store)
            }
        }
        .padding(20)
        .frame(width: Self.width)
        .fixedSize(horizontal: false, vertical: true)
        .onDisappear {
            store.send(.settings(.paneLeft))
        }
    }
}

#Preview {
    SettingsPaneView(store: .preview(), pane: .general)
}
