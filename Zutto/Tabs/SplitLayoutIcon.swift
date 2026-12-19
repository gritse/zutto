//
//  SplitLayoutIcon.swift
//  Zutto
//

import SwiftUI
import ZuttoRelay

/// The icon before the label of a tab of three panes or more: one of two, side by side
/// or one above the other, after how the whole tab is divided.
struct SplitLayoutIcon: View {
    let axis: CatalogSplitAxis

    var body: some View {
        Image(systemName: axis == .horizontal ? "rectangle.split.2x1" : "rectangle.split.1x2")
            .foregroundStyle(.secondary)
            .accessibilityLabel(Text("Split tab"))
    }
}

#Preview {
    HStack {
        SplitLayoutIcon(axis: .horizontal)
        SplitLayoutIcon(axis: .vertical)
    }
    .padding()
}
