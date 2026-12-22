//
//  SettingsPaneView.swift
//  Zutto
//

import SwiftUI

/// One tab of the settings window: labels on the left ending in one line, controls on
/// the right beginning in one, and space between the groups.
struct SettingsPaneView: View {
    let store: WorkspacesStore
    let pane: SettingsPane

    private static let width: CGFloat = 680
    private static let groupSpacing: CGFloat = 12

    var body: some View {
        Form {
            ForEach(pane.groups) { group in
                if group.id != pane.groups.first?.id {
                    Spacer()
                        .frame(height: Self.groupSpacing)
                }

                ForEach(group.rows) { row in
                    SettingsRowView(store: store, row: row)
                }
            }
        }
        .formStyle(.columns)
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
