//
//  RowKeyStyle.swift
//  Zutto
//

import SwiftUI

/// How a key of the row looks: as large as a finger needs it, darker under one, and on a
/// lit ground while it is held.
struct RowKeyStyle: ButtonStyle {
    static let size: CGFloat = 44

    var isLit = false

    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 19, weight: .medium))
            .foregroundStyle(isLit ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            .frame(width: Self.size, height: Self.size)
            .background {
                if isLit {
                    Circle()
                        .fill(.tint)
                        .padding(4)
                }
            }
            .opacity(isEnabled ? (configuration.isPressed ? 0.4 : 1) : 0.3)
            .contentShape(.rect)
    }
}
