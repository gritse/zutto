//
//  TitleLabel.swift
//  Zutto
//

import SwiftUI

/// An icon at the left, and a name in the middle.
struct TitleLabel: View {
    let icon: ListRowIcon
    let name: Text

    /// The icon with the room at both sides of it.
    private static let iconRoom: CGFloat = 46

    var body: some View {
        ZStack(alignment: .leading) {
            ListRowIconView(icon: icon)
                .padding(.leading, 12)

            // As much room is left at the right as the icon takes, so that the name is in
            // the middle. One that is too long for that has the room too.
            ViewThatFits(in: .horizontal) {
                line
                    .padding(.horizontal, Self.iconRoom)

                line
                    .padding(.leading, Self.iconRoom)
                    .padding(.trailing, 12)
            }
            .frame(maxWidth: .infinity)
        }
        .frame(minHeight: 44)
    }

    private var line: some View {
        name
            .font(.body.weight(.medium))
            .lineLimit(1)
    }
}

#Preview {
    TitleLabel(icon: .symbol("cart", .blue), name: Text(verbatim: "zsh"))
}
