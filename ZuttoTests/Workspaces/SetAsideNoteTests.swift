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
    /// The height of a view asked about a width, with any height it likes.
    private func height(of view: some View, atWidth width: CGFloat) -> CGFloat {
        NSHostingController(rootView: view).sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude)).height
    }

    /// The tallest the note may be: as many lines of its font as its line limit, and its
    /// padding.
    private var tallestNote: CGFloat {
        let lines = Array(repeating: "Set", count: SetAsideNote.lineLimit).joined(separator: "\n")

        return ceil(height(of: Text(lines).font(.caption), atWidth: 1000) + 2 * SetAsideNote.verticalPadding)
    }

    /// Asked about any width, down to none, the note is no taller than its line limit:
    /// the window's minimum height is made from it.
    @Test(arguments: [0, 1, 40, 144, 160, 200, 320] as [CGFloat])
    func heightIsBoundedAtAnyWidth(width: CGFloat) {
        #expect(height(of: SetAsideNote {}, atWidth: width) <= tallestNote)
    }
}
