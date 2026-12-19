//
//  SplitLayoutIcon.swift
//  Zutto
//

import SwiftUI

/// The icon before the label of a tab of three panes or more: one of two, side by side
/// or one above the other, after how the whole tab is divided.
struct SplitLayoutIcon: View {
    let sideBySide: Bool

    /// How many panes the tab has, which VoiceOver says.
    let panes: Int

    var body: some View {
        Image(systemName: sideBySide ? "rectangle.split.2x1" : "rectangle.split.1x2")
            .foregroundStyle(.secondary)
            .accessibilityLabel(Text("\(panes) panes"))
    }
}

#Preview {
    HStack {
        SplitLayoutIcon(sideBySide: true, panes: 3)
        SplitLayoutIcon(sideBySide: false, panes: 4)
    }
    .padding()
}
