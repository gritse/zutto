//
//  EditedList.swift
//  ZuttoMobileUITests
//

import XCTest

/// The app's list while it is edited, over workspaces a test made on the test machine.
@MainActor
struct EditedList {
    let app: XCUIApplication
    let machine: TestMachine

    /// The ids of the workspaces and folders by their names.
    let ids: [String: String]

    /// Another Zutto moves a workspace to a place at the top level.
    func move(_ name: String, to index: Int) -> TestMachine.Event {
        .ask(#"{"ask":"move","id":1,"workspace":"\#(ids[name] ?? "")","index":\#(index),"folder":""}"#)
    }

    /// Lifts a workspace's row, moves it slowly to the lower edge of another one's, and lets
    /// go after a while.
    ///
    /// The rest before the movement is short on purpose: a row that rests for 3 s does not
    /// follow the finger in the Simulator of iOS 27.3.
    ///
    /// What happens meanwhile is timed from before the row is pressed, as the drag holds the
    /// test's thread. On a very busy Mac it can come while the row is only lifted, when the
    /// list is not held yet: a failure there is to be taken for that first.
    func drag(
        _ name: String,
        below other: String,
        holding seconds: TimeInterval = 2,
        while events: [(after: TimeInterval, event: TestMachine.Event)] = []
    ) {
        let from = app.row(name).awaited().frame
        let to = app.row(other).awaited().frame
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let done = machine.later(events)

        origin.withOffset(CGVector(dx: from.midX, dy: from.midY)).press(
            forDuration: 1.5,
            thenDragTo: origin.withOffset(CGVector(dx: to.midX, dy: to.maxY)),
            withVelocity: XCUIGestureVelocity(35),
            thenHoldForDuration: seconds
        )

        done.wait()
        XCTAssertEqual(app.state, .runningForeground, "the app ended under the drag")
    }

    /// Waits until the machine has its top level in this order, and the app shows it.
    func awaitOrder(_ names: [String], file: StaticString = #filePath, line: UInt = #line) throws {
        try awaitTheMachine(file: file, line: line) { $0 == names }
        try awaitItSettles(file: file, line: line)
    }

    /// Waits until the app shows the workspaces of the top level in the machine's order.
    func awaitItSettles(file: StaticString = #filePath, line: UInt = #line) throws {
        app.awaitConnected(file: file, line: line)

        var names: [String] = []

        // Asked again each time, as the drop may only be on its way to the machine.
        for _ in 0..<20 {
            names = try machine.catalog().names().filter { $0 != "Box" }

            if shown(names) == names {
                break
            }

            RunLoop.current.run(until: .now + 0.5)
        }

        // Said in the log, as a test under which the connection goes takes any order.
        XCTContext.runActivity(named: "The machine has \(names)") { _ in }
        XCTAssertEqual(shown(names), names, "the app does not show the machine's order", file: file, line: line)
        XCTAssertEqual(app.state, .runningForeground, "the app ended after the drag", file: file, line: line)
    }

    private func awaitTheMachine(file: StaticString, line: UInt, _ holds: ([String]) -> Bool) throws {
        var names: [String] = []

        for _ in 0..<40 {
            names = try machine.catalog().names()

            if holds(names) {
                return
            }

            RunLoop.current.run(until: .now + 0.5)
        }

        XCTFail("the machine has \(names)", file: file, line: line)
    }

    /// The names whose rows are in sight, from the top down.
    private func shown(_ names: [String]) -> [String] {
        names
            .map { (name: $0, row: app.row($0)) }
            .filter { $0.row.exists }
            .map { (name: $0.name, top: $0.row.frame.minY) }
            .sorted { $0.top < $1.top }
            .map(\.name)
    }
}
