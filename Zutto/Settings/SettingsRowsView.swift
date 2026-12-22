//
//  SettingsRowsView.swift
//  Zutto
//

import SwiftUI

/// Rows of settings: labels on the left ending in one line, controls on the right
/// beginning in one, and space between the groups.
struct SettingsRowsView: View {
    let store: WorkspacesStore
    let groups: [SettingsGroup]

    private static let groupSpacing: CGFloat = 12

    var body: some View {
        Form {
            ForEach(groups) { group in
                if group.id != groups.first?.id {
                    Spacer()
                        .frame(height: Self.groupSpacing)
                }

                ForEach(group.rows) { row in
                    SettingsRowView(store: store, row: row)
                }
            }
        }
        .formStyle(.columns)
    }
}

#Preview {
    SettingsRowsView(store: .preview(), groups: SettingsPane.window.groups)
        .padding()
}
