//
//  PagesBackground.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// The terminal's background on the whole screen, also under the bar. Under a swipe it is a
/// page with round corners, as the screen has them, and the page that comes is beside it.
struct PagesBackground: View {
    let pager: TabPager
    let color: Color

    private static let cornerRadius: CGFloat = 44

    var body: some View {
        GeometryReader { screen in
            let place = pager.progress * (screen.size.width + TabPager.gap)

            if pager.isMoving {
                ZStack {
                    Color(.systemGray4)

                    page
                        .offset(x: place)

                    if pager.neighbour != nil {
                        page
                            .offset(x: place + pager.distance(ofWidth: screen.size.width))
                    }
                }
            } else {
                color
            }
        }
        .ignoresSafeArea()
    }

    private var page: some View {
        RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
            .fill(color)
    }
}

#Preview {
    PagesBackground(pager: TabPager(ZuttoStore.preview().tabsWithNews[0].id), color: .black)
}
