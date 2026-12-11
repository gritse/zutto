//
//  SetAsideNoteTests.swift
//  ZuttoTests
//

import AppKit
import SwiftUI
import Testing
@testable import Zutto

@MainActor
struct SetAsideNoteTests {
    /// The note's height at a width, as the sidebar's bottom bar asks for it.
    private func height(atWidth width: CGFloat) -> CGFloat {
        let host = NSHostingController(rootView: SetAsideNote {})

        return host.sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude)).height
    }

    /// Asked about any width, down to none, the note stays a few lines tall: the
    /// window's minimum height is made from it.
    @Test(arguments: [0, 1, 40, 144, 160, 200, 320] as [CGFloat])
    func heightIsBoundedAtAnyWidth(width: CGFloat) {
        #expect(height(atWidth: width) <= 100)
    }

    @Test func noteAtNormalWidthIsNotTallerThanAtNarrowWidth() {
        #expect(height(atWidth: 320) <= height(atWidth: 144))
    }
}
