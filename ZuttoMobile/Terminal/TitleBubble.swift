//
//  TitleBubble.swift
//  Zutto
//

import SwiftUI

/// An icon at the left and a name in the middle, on glass. In a bubble that has little room,
/// as one of two during a swipe, the icon goes and the name has it all.
struct TitleBubble: View {
    let icon: ListRowIcon
    let name: Text
    let width: CGFloat

    /// Hears where the middle of the name is, in the window. With the icon it is not always the bubble's.
    var nameMoved: (CGFloat) -> Void = { _ in }

    /// The icon with the room at both sides of it.
    private static let iconRoom: CGFloat = 46

    var body: some View {
        let showsIcon = width >= 130

        ZStack(alignment: .leading) {
            ListRowIconView(icon: icon)
                .padding(.leading, 12)
                // It fades alone: its place goes with the bubble.
                .animation(.easeOut(duration: 0.15)) { $0.opacity(showsIcon ? 1 : 0) }

            ZStack {
                if showsIcon {
                    // As much room is left at the right as the icon takes, so that the name
                    // is in the middle. One that is too long for that has the room too.
                    ViewThatFits(in: .horizontal) {
                        line
                            .padding(.horizontal, Self.iconRoom)

                        line
                            .padding(.leading, Self.iconRoom)
                            .padding(.trailing, 12)
                    }
                } else {
                    line
                        .minimumScaleFactor(0.7)
                        .padding(.horizontal, 10)
                }
            }
            .frame(maxWidth: .infinity)
        }
        .opacity(TitleSplit.opacity(in: width))
        .frame(width: width, height: 44)
        .clipShape(.capsule)
        .glassEffect(in: .capsule)
    }

    private var line: some View {
        name
            .font(.body.weight(.medium))
            .lineLimit(1)
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).midX } action: { nameMoved($0) }
    }
}

#Preview {
    VStack {
        TitleBubble(icon: .symbol("cart", .blue), name: Text(verbatim: "zsh"), width: 210)
        TitleBubble(icon: .symbol("plus", .secondary), name: Text(verbatim: "New Tab"), width: 90)
    }
}
