//
//  ReorderLiveUITests.swift
//  ZuttoMobileUITests
//

import XCTest

/// Workspaces dragged in the edited list, on a real connection: to another place, into a
/// folder, while another Zutto changes the same list, and while the connection goes. A list
/// that changed under a drag once ended the app on iOS 27.3. They run with
/// `ZuttoEngine/Tools/test-app.sh` alone, and are skipped otherwise.
@MainActor
final class ReorderLiveUITests: XCTestCase {
    private var machine: TestMachine?

    override func setUp() async throws {
        continueAfterFailure = false

        let machine = try TestMachine()

        machine.network("pass")
        self.machine = machine
    }

    override func tearDown() async throws {
        machine?.network("pass")
    }

    func testAWorkspaceIsDraggedToAnotherPlaceAndIntoAFolder() throws {
        let list = try editedList()

        list.drag("one", below: "three")
        try list.awaitOrder(["two", "three", "one", "four", "Box"])

        // Onto the row that is in the folder.
        list.drag("two", below: "inner")
        try list.awaitOrder(["three", "one", "four", "Box"])
        XCTAssertEqual(try list.machine.catalog().names(in: list.ids["Box"]).sorted(), ["inner", "two"])
    }

    func testAnotherZuttoChangesTheListUnderADrag() throws {
        let list = try editedList()

        // There and back three times, from when the finger moves. A list that changes in the
        // moment before, with the row lifted, is not held yet (the engine's README).
        let moves = (0..<6).map { number in
            (after: number == 0 ? 3 : 0.5, event: list.move("four", to: number.isMultiple(of: 2) ? 1 : 3))
        }

        list.drag("one", below: "three", while: moves)
        try list.awaitOrder(["two", "three", "one", "four", "Box"])
    }

    /// The connection goes while the row is in the air, and is still gone at the drop: the
    /// change cannot be made, which is said, and the list is the machine's.
    func testTheConnectionGoesUnderADragAndStaysAway() throws {
        let list = try editedList()

        list.drag("one", below: "three", while: [
            (after: 3.0, event: .network("refuse")),
            (after: 0.0, event: .network("cut")),
        ])

        // The drag was not taken away: its drop was a change, which failed.
        let alert = list.app.alerts["Not Done"].awaited(within: 20)

        alert.buttons["OK"].tap()
        alert.awaitGone()

        list.machine.network("pass")
        try list.awaitOrder(["one", "two", "three", "four", "Box"])
    }

    /// It comes back under the same drag, with a list that another Zutto changed meanwhile:
    /// the drop still counts. Where among the others it lands then is not said here.
    func testTheConnectionGoesAndComesBackUnderADrag() throws {
        let list = try editedList()

        list.drag("one", below: "three", holding: 9, while: [
            (after: 2.5, event: .network("refuse")),
            (after: 0.0, event: .network("cut")),
            (after: 0.5, event: list.move("four", to: 0)),
            (after: 1.0, event: .network("pass")),
        ])

        try list.awaitItSettles()
        XCTAssertNotEqual(try list.machine.catalog().names(), ["four", "one", "two", "three", "Box"], "the drag was lost")
        XCTAssertFalse(list.app.alerts["Not Done"].exists)
    }

    /// The app's list while it is edited, over workspaces of the test's own.
    private func editedList() throws -> EditedList {
        let machine = try XCTUnwrap(machine)
        let ids = try machine.makeList(["one", "two", "three", "four"], folder: "Box", with: "inner")
        let app = try XCUIApplication.launched(on: machine)

        app.row("one").awaited()
        app.row("inner").awaited()
        app.chooseFromMenu("Edit")
        app.buttons["Edit one"].awaited()

        return EditedList(app: app, machine: machine, ids: ids)
    }
}
