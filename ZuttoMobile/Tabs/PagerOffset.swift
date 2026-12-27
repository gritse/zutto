//
//  PagerOffset.swift
//  Zutto
//

import SwiftUI

/// Moves the terminal with a swipe on its title.
struct PagerOffset: ViewModifier {
    let pager: TabPager

    func body(content: Content) -> some View {
        content
            .offset(x: pager.offset)
    }
}
