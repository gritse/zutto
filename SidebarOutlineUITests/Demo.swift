//
//  Demo.swift
//  SidebarOutlineUITests
//

import XCTest

/// The demo app, driven by the mouse as a person drives it.
///
/// The names of its rows are in `DemoContent`. The order is read from the text the demo
/// writes it in: `mac(w1 A(a1 a2) …)`, a collapsed folder with a `-`.
@MainActor struct Demo {
    let app = XCUIApplication()

    /// Half of a row, from a title's middle to the row's edge.
    static let halfRow = 16.5

    /// Where the pointer is, from the window's leading edge, for a drop inside a folder
    /// of the group and for one right after it.
    static let insideFolder = 100.0
    static let outsideFolder = 26.0

    /// Where the arrow of a folder of the group is, from the window's leading edge.
    static let folderArrow = 18.0

    init(content: String = "mixed") {
        app.launchArguments = ["-content", content, "-ApplePersistenceIgnoreState", "YES"]
        app.launch()
    }

    var order: String {
        app.staticTexts["order"].value as? String ?? ""
    }

    var log: String {
        app.staticTexts["log"].value as? String ?? ""
    }

    /// The title of a row: a text, or a heading for a folder.
    func title(_ id: String) -> XCUIElement {
        app.outlines.descendants(matching: .any)[id].firstMatch
    }

    /// The titles of the rows that are drawn as selected.
    var selectedRows: [String] {
        app.outlines.outlineRows
            .matching(NSPredicate(format: "selected == true"))
            .allElementsBoundByIndex
            .map { $0.staticTexts.firstMatch.value as? String ?? "?" }
    }

    func point(_ id: String, x: Double? = nil, below: Double = 0) -> XCUICoordinate {
        let title = title(id)
        let window = app.windows.firstMatch
        let frame = title.frame

        return window.coordinate(withNormalizedOffset: .zero).withOffset(
            CGVector(dx: x ?? frame.midX - window.frame.minX, dy: frame.midY - window.frame.minY + below)
        )
    }

    /// Puts the pointer on a header, which shows its arrow, and says where the arrow is: its
    /// middle is 10.5 points after the header's last button. The arrow is the outline's own
    /// drawing, and nothing to the accessibility tree.
    func showArrow(of title: String) -> XCUICoordinate {
        let window = app.windows.firstMatch
        let buttons = app.outlines.buttons

        self.title(title).hover()
        XCTAssertTrue(buttons["New Workspace"].waitForExistence(timeout: 5))

        let end = buttons.allElementsBoundByIndex.map(\.frame.maxX).max() ?? 0

        return point(title, x: end - window.frame.minX + 10.5)
    }

    /// Drags a tab onto a place.
    func dragTab(_ number: Int, to place: XCUICoordinate, holding: TimeInterval = 0.2) {
        app.staticTexts["tab \(number)"]
            .coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .click(forDuration: 0.1, thenDragTo: place, withVelocity: .default, thenHoldForDuration: holding)
    }

    /// Drags a row by its title.
    func drag(_ id: String, to place: XCUICoordinate, holding: TimeInterval = 0.2) {
        point(id).click(forDuration: 0.1, thenDragTo: place, withVelocity: .default, thenHoldForDuration: holding)
    }

    /// Waits until the order, or the log, has a text in it.
    func waitFor(_ text: String, in identifier: String = "order", file: StaticString = #filePath, line: UInt = #line) {
        let shown = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value CONTAINS %@", text),
            object: app.staticTexts[identifier]
        )

        if XCTWaiter().wait(for: [shown], timeout: 5) != .completed {
            XCTFail("“\(text)” is not in \(identifier): \(identifier == "log" ? log : order)", file: file, line: line)
        }
    }
}

extension XCUIElement {
    func optionClick() {
        XCUIElement.perform(withKeyModifiers: .option) {
            click()
        }
    }
}

extension XCUICoordinate {
    func optionClick() {
        XCUIElement.perform(withKeyModifiers: .option) {
            click()
        }
    }
}
