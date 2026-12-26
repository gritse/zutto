//
//  RowLayoutTests.swift
//  SidebarOutlineTests
//

import AppKit
import SwiftUI
import Testing
@testable import SidebarOutline

/// Where a row that is no header has its buttons, and that nothing else moves for them.
struct RowLayoutTests {
    /// Where the parts of the row are, as SwiftUI lays them out.
    private final class Places {
        var icon = CGRect.null
        var title = CGRect.null
        var button = CGRect.null
    }

    private static let width: CGFloat = 200

    /// A row as Zutto's folders have it, a little higher than a plain one.
    private struct LaidOutRow: View {
        let name: String
        let badge: String?
        let places: Places

        var body: some View {
            Label {
                Text(name)
                    .lineLimit(1)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .outlineRow) } action: { places.title = $0 }
            } icon: {
                Image(systemName: "folder")
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .outlineRow) } action: { places.icon = $0 }
            }
            .padding(.vertical, 3)
            .outlineBadge(badge.map { Text($0) })
        }
    }

    /// A row in a view of its own, with the button shown or not.
    private struct Shown {
        let places = Places()
        let look: OutlineRowLook
        let view: NSView

        var height: CGFloat { view.intrinsicContentSize.height }

        init(
            _ name: String,
            badge: String?,
            size: SidebarRowSize,
            direction: LayoutDirection = .leftToRight,
            width: CGFloat = RowLayoutTests.width
        ) {
            look = OutlineRowLook(size: size)

            let places = places
            let button = Button("New", systemImage: "plus.circle") {}
                .imageScale(.large)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .outlineRow) } action: { places.button = $0 }
            let root = OutlineRowRoot(
                row: LaidOutRow(name: name, badge: badge, places: places),
                isHeader: false,
                look: look,
                actions: AnyView(button),
                isExpanded: false,
                toggle: {},
                access: nil
            )

            view = NSHostingView(rootView: root.environment(\.layoutDirection, direction))
            view.frame = NSRect(x: 0, y: 0, width: width, height: view.intrinsicContentSize.height)
            view.layoutSubtreeIfNeeded()
        }

        /// The row as it is drawn now.
        func picture() throws -> Data {
            view.layoutSubtreeIfNeeded()

            let picture = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))

            view.cacheDisplay(in: view.bounds, to: picture)

            return try #require(picture.tiffRepresentation)
        }

        func showButton() async throws {
            look.showsActions = true
            try await wait {
                view.layoutSubtreeIfNeeded()

                return !places.button.isNull
            }
        }
    }

    @Test(arguments: [SidebarRowSize.small, .medium, .large], ["3", nil] as [String?])
    func theButtonMovesNothing(size: SidebarRowSize, badge: String?) async throws {
        let shown = Shown("Infra", badge: badge, size: size)

        try await wait { !shown.places.title.isNull && !shown.places.icon.isNull }

        let height = shown.height
        let icon = shown.places.icon
        let title = shown.places.title

        try await shown.showButton()
        #expect(shown.height == height)
        #expect(shown.places.icon == icon)
        #expect(shown.places.title == title)

        // At the end of the row, where the badge ends, and in the middle of the name's capital
        // letters, as the icon is.
        let button = shown.places.button

        #expect(abs(button.maxX - (Self.width - OutlineBadge.spaceAfter)) < 0.01)
        #expect(abs(button.midY - icon.midY) <= 0.5)
        #expect(button.minY >= 0)
        #expect(button.maxY <= height)
    }

    /// It has the size it has on a header.
    @Test func theButtonHasOneSizeAtEveryIconSize() async throws {
        var sizes: Set<[CGFloat]> = []

        for size in [SidebarRowSize.small, .medium, .large] {
            let shown = Shown("Infra", badge: nil, size: size)

            try await shown.showButton()
            sizes.insert([shown.places.button.width, shown.places.button.height])
        }

        #expect(sizes.count == 1)
    }

    /// Also when the badge is wider than the button, which leaves the name more room then. The
    /// name's own end is at a letter's, so it is less than two letters before its room's end.
    @Test(arguments: ["3", "1234567", nil] as [String?])
    func aLongNameEndsBeforeTheButton(badge: String?) async throws {
        let shown = Shown("A very long name that does not fit the sidebar", badge: badge, size: .medium)

        try await shown.showButton()
        try await wait {
            shown.view.layoutSubtreeIfNeeded()

            let room = shown.places.button.minX - OutlineButtons.spaceBefore - shown.places.title.maxX

            return room > -0.01 && room < 15
        }
    }

    /// A name is cut only when it would come nearer to the button than that.
    @Test(arguments: [SidebarRowSize.small, .medium, .large], ["3", nil] as [String?])
    func aNameThatEndsRightBeforeTheButtonIsWhole(size: SidebarRowSize, badge: String?) async throws {
        let wide = Shown("Charlie", badge: badge, size: size)

        try await wide.showButton()

        let whole = wide.places.title
        let narrowest = whole.maxX + OutlineButtons.spaceBefore + wide.places.button.width + OutlineBadge.spaceAfter

        for (width, isWhole) in [(narrowest, true), (narrowest - 1, false)] {
            let shown = Shown("Charlie", badge: badge, size: size, width: width)

            try await shown.showButton()
            try await wait { !shown.places.title.isNull && (shown.places.title.width == whole.width) == isWhole }
            #expect(shown.places.title.minX == whole.minX)
        }
    }

    /// The button is in the badge's place: nothing of the badge is drawn beside or under it.
    @Test(arguments: [SidebarRowSize.small, .medium, .large])
    func theBadgeIsNotDrawnWhileTheButtonShows(size: SidebarRowSize) async throws {
        let badged = Shown("Infra", badge: "37", size: size)
        let plain = Shown("Infra", badge: nil, size: size)
        let picture = try badged.picture()

        #expect(try picture != plain.picture())

        try await badged.showButton()
        try await plain.showButton()
        #expect(try badged.picture() == plain.picture())
        #expect(try badged.picture() != picture)

        badged.look.showsActions = false
        #expect(try badged.picture() == picture)
    }

    @Test func fromRightToLeftTheButtonIsAtTheLeft() async throws {
        let shown = Shown("Infra", badge: "3", size: .medium, direction: .rightToLeft)

        try await shown.showButton()
        #expect(shown.places.button.minX < shown.places.title.minX)
    }
}
