//
//  CatalogNoteViewTests.swift
//  ZuttoTests
//

import AppKit
import SwiftUI
import Testing
@testable import Zutto

@MainActor
struct CatalogNoteViewTests {
    /// The height of a view asked about a width, with any height it likes.
    private func height(of view: some View, atWidth width: CGFloat) -> CGFloat {
        NSHostingController(rootView: view).sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude)).height
    }

    /// Asked about any width, down to none, the bar above a terminal is no taller than
    /// its line limit: the window's minimum height is made from it.
    @Test(arguments: [0, 40, 200, 480] as [CGFloat])
    func barHeightIsBoundedAtAnyWidth(width: CGFloat) {
        let note = CatalogNote.unreachable(.notListening("No such file or directory"))
        let bar = CatalogNoteView(note: note, config: Config(), isBar: true, retry: {})
        let lines = Array(repeating: "Set", count: CatalogNoteView.barLineLimit).joined(separator: "\n")
        let tallest = ceil(height(of: Text(lines), atWidth: 1000) + 2 * CatalogNoteView.barPadding)

        #expect(height(of: bar, atWidth: width) <= tallest)
    }
}
