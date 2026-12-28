//
//  NoticeInFieldTests.swift
//  ZuttoMobileTests
//

import SwiftUI
import Testing
import UIKit
@testable import ZuttoEngine
@testable import ZuttoMobile
import ZuttoTerminal

/// The button of a notice goes into the field where the field leaves it no room. Were the field lower with it, the
/// notice would have room again: SwiftUI broke that circle off in the middle, with a height that was not the field's.
@MainActor
@Suite(.timeLimit(.minutes(3)), .serialized)
struct NoticeInFieldTests {
    /// What needs four lines beside Send with the largest text, and two in the whole width.
    private static let circling = "Look at both\nwhat differs,"

    private static let texts = ["", "make", circling, "Look at both\nand say what differs,\nin a few words", String(repeating: "word ", count: 40)]

    private static let widths: [CGFloat] = [320, 375, 390, 402, 420, 440, 667, 750, 874, 956]

    private struct Field: Hashable {
        let text: String
        let width: CGFloat
        let hasButton: Bool
    }

    @MainActor
    private final class Heights {
        var all: [Field: CGFloat] = [:]
    }

    /// The fields of all texts and widths at once, over each other, in a window: the text size reaches them there alone.
    private struct Fields: View {
        let store: ZuttoStore
        let notice: TerminalNotice
        let heights: Heights

        var body: some View {
            ZStack {
                ForEach(NoticeInFieldTests.texts, id: \.self) { text in
                    ForEach(NoticeInFieldTests.widths, id: \.self) { width in
                        ForEach([false, true], id: \.self) { hasButton in
                            field(Field(text: text, width: width, hasButton: hasButton))
                        }
                    }
                }
            }
        }

        private func field(_ field: Field) -> some View {
            let terminal = store.terminal(for: store.tabsWithNews[0].id)
            let drafts = MessageDrafts(Messages(files: MessageFiles(folder: URL(filePath: "/nowhere"))))

            drafts.write(field.text, in: terminal.id)

            // An iPhone is upright below this width.
            return MessageBar(terminal: terminal, drafts: drafts, notice: field.hasButton ? notice : nil)
                .environment(store)
                .environment(\.verticalSizeClass, field.width < 500 ? .regular : .compact)
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { heights.all[field] = $0 }
                .frame(width: field.width)
        }
    }

    @Test(arguments: [UIContentSizeCategory.large, .extraExtraExtraLarge, .accessibilityMedium, .accessibilityExtraExtraExtraLarge])
    func theFieldGetsNoLowerWithTheButton(size: UIContentSizeCategory) async throws {
        let heights = Heights()
        let screen = try HostedScreen(Fields(store: .preview(), notice: #require(TerminalNotice(.shownElsewhere)), heights: heights))

        defer { screen.close() }

        screen.window.traitOverrides.preferredContentSizeCategory = size
        #expect(await eventually { heights.all.count == Self.texts.count * Self.widths.count * 2 })
        try await Task.sleep(for: .seconds(1))

        // The size is there: a line of the largest is three times as high.
        let line = try #require(heights.all[Field(text: "make", width: 402, hasButton: false)])

        #expect((line > 100) == (size == .accessibilityExtraExtraExtraLarge), "\(line)")

        for text in Self.texts {
            for width in Self.widths {
                let without = try #require(heights.all[Field(text: text, width: width, hasButton: false)])
                let with = try #require(heights.all[Field(text: text, width: width, hasButton: true)])

                #expect(with >= without, "\(text) at \(width)")

                // Whatever the terminal's height: once the button is in the field it stays there.
                let settles = stride(from: 40, through: 900, by: 3).allSatisfy { height in
                    [38, 60, 89].allSatisfy { button in
                        !NoticePlace.isFull(for: button, in: CGFloat(height), covered: without - KeyRow.height)
                            || NoticePlace.isFull(for: button, in: CGFloat(height), covered: with - KeyRow.height)
                    }
                }

                #expect(settles, "\(text) at \(width)")
            }
        }
    }
}
