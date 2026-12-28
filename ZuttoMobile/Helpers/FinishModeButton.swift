//
//  FinishModeButton.swift
//  Zutto
//

import SwiftUI

/// The button that ends a mode of the list, in the place of the menu that began it. It
/// draws its own ground, for an item whose shared one is hidden: the system turns the
/// menu's glass into the next button's, and tints that only once the menu has closed.
struct FinishModeButton: View {
    let finish: () -> Void

    var body: some View {
        Button { finish() } label: {
            Image(systemName: "checkmark")
                .font(.title3.weight(.medium))
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(.tint, in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Done"))
    }
}

#Preview {
    FinishModeButton {}
}
