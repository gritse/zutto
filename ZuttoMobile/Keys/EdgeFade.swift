//
//  EdgeFade.swift
//  Zutto
//

import SwiftUI

/// Fades a row out at the ends behind which there is more of it to scroll to.
struct EdgeFade: ViewModifier {
    private static let length: CGFloat = 36

    /// Whether there is more before what is seen, and behind it.
    @State private var hasMoreBefore = false
    @State private var hasMoreBehind = false

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: [Bool].self) { scroll in
                [scroll.visibleRect.minX > 1, scroll.visibleRect.maxX < scroll.contentSize.width - 1]
            } action: { _, more in
                withAnimation(.easeOut(duration: 0.15)) {
                    hasMoreBefore = more[0]
                    hasMoreBehind = more[1]
                }
            }
            .mask {
                HStack(spacing: 0) {
                    LinearGradient(colors: [.black.opacity(hasMoreBefore ? 0 : 1), .black], startPoint: .leading, endPoint: .trailing)
                        .frame(width: Self.length)

                    Color.black

                    LinearGradient(colors: [.black, .black.opacity(hasMoreBehind ? 0 : 1)], startPoint: .leading, endPoint: .trailing)
                        .frame(width: Self.length)
                }
            }
    }
}
