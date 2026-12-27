//
//  RowKeyStyle.swift
//  Zutto
//

import SwiftUI

/// How a key of the row looks: as large as a finger needs it, darker under one, and on a
/// lit ground while it is held.
///
/// Its colours are made paler and not the whole key: under the row's fading ends
/// (`EdgeFade`) the system draws what lies on glass in full, whatever opacity it has.
struct RowKeyStyle: ButtonStyle {
    static let size: CGFloat = 44

    var isLit = false

    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let strength = isEnabled ? (configuration.isPressed ? 0.4 : 1) : 0.3

        return configuration.label
            .font(.system(size: 19, weight: .medium))
            .foregroundStyle((isLit ? Color.white : .primary).opacity(strength))
            .frame(width: Self.size, height: Self.size)
            .background {
                if isLit {
                    Circle()
                        .fill(Color.accentColor.opacity(strength))
                        .padding(4)
                }
            }
            .contentShape(.rect)
    }
}
