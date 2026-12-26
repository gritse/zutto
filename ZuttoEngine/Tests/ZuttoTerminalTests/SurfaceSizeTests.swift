//
//  SurfaceSizeTests.swift
//  ZuttoTerminalTests
//

#if os(iOS)

import Foundation
import SwiftTerm
import SwiftUI
import Testing
import UIKit
@testable import ZuttoClient
@testable import ZuttoEngine
@testable import ZuttoProtocol
@testable import ZuttoTerminal

/// The size a session is told, and the style a view has, with the real view in the
/// Simulator: no size from a surface that holds no terminal, one size for a turn,
/// whole rows in the surface, and a style that changed while the view waited.
@MainActor
@Suite(.serialized)
struct SurfaceSizeTests {
    private let played = PlayedShell()

    private var controller: SurfaceController {
        played.controller
    }

    private var shell: any TabShelling {
        played.shell
    }

    /// A surface that is laid out with no height when its tab attaches: the session
    /// is told no size, and the surface's own once it has one.
    @Test(arguments: [0, 5])
    func aSurfaceThatHoldsNoRowTellsNoSize(height: Int) async throws {
        var grids: [TerminalGrid] = []

        played.setHeight(CGFloat(height))
        shell.onGrid = { grids.append($0) }
        shell.attach(for: controller.number)

        #expect(played.sizes.isEmpty)
        #expect(played.client.calls.last == .attach)

        // The paint comes in the size the session has, as another window's.
        await played.paint("hello", cols: 100, rows: 30)
        shell.place(in: controller.number)
        await played.settle()

        #expect(played.sizes.isEmpty)

        played.setHeight(600)
        #expect(await played.eventually { played.sizes.count == 1 })
        await played.settle()

        let size = try #require(played.sizes.first)

        #expect(played.sizes.count == 1)
        #expect(size.cols > 40 && size.cols < 60)
        #expect(size.rows > 30 && size.rows < 45)
        #expect(grids.last == TerminalGrid(columns: size.cols, rows: size.rows))
    }

    /// A painted view whose surface shrinks to less than a row, as under a keyboard
    /// in landscape: the session keeps its size, and so does the view's terminal
    /// with what is on it. One row is a size, and is told.
    @Test func aSurfaceThatShrinksToLessThanARowTellsNoSize() async throws {
        try await played.painted("hello")
        await played.settle()

        let before = played.told
        let view = try #require(played.view)
        let grid = view.terminalDimensions
        let row = view.cellSize.height

        for height in [5, 0, row - 1] {
            played.setHeight(height)
            await played.settle()

            #expect(played.told == before, "at \(height) points")
            #expect(view.terminalDimensions.rows == grid.rows, "at \(height) points")
        }

        played.setHeight(600)
        await played.settle()
        #expect(played.told == before)

        played.setHeight(row + 2)
        #expect(await played.eventually { played.sizes.last?.rows == 1 })
        #expect(played.sizes.last?.cols == grid.cols)
    }

    /// Less than two columns is no terminal either.
    @Test func aSurfaceOfLessThanTwoColumnsTellsNoSize() async throws {
        try await played.painted("hello")
        await played.settle()

        let before = played.told

        controller.view.frame = CGRect(x: 0, y: 0, width: 10, height: 600)
        controller.view.layoutIfNeeded()
        await played.settle()

        #expect(played.told == before)
    }

    /// The view is laid out in whole rows from the surface's top, so a height that
    /// changes by less than a row moves nothing in it, and tells nothing.
    @Test func theViewIsLaidOutInWholeRows() async throws {
        try await played.painted()
        await played.settle()

        let view = try #require(played.view)
        let row = view.cellSize.height
        let rows = view.terminalDimensions.rows
        let before = played.told

        #expect(view.frame.minY == 0)
        #expect(view.frame.width == 390)
        #expect(view.frame.height >= CGFloat(rows) * row && view.frame.height < CGFloat(rows) * row + 1)
        #expect(view.frame.height <= 600)

        // Scrollback, and then heights within the same count of rows.
        played.client.emit(.shellPrinted(Array((1...80).map { "line \($0)\r\n" }.joined().utf8), read: 1))
        await played.settle()

        let whole = CGFloat(rows) * row
        let frame = view.frame
        let offset = view.contentOffset.y

        for height in [whole + row - 1, whole + 1, whole + row / 2] where height < 600 + row {
            played.setHeight(height)
            await played.settle()

            #expect(view.frame == frame, "at \(height) points")
            #expect(view.contentOffset.y == offset, "at \(height) points")
            #expect(view.terminalDimensions.rows == rows, "at \(height) points")
        }

        #expect(played.told == before)

        // A row less is another size, and the last rows stand at the view's end.
        played.setHeight(whole - 1)
        #expect(await played.eventually { played.sizes.last?.rows == rows - 1 })
        #expect(abs(view.contentOffset.y - (view.contentSize.height - view.bounds.height)) < 1.5)
    }

    /// A turn of the phone is one change of size, held from when UIKit says that it
    /// will until it is over: none of the sizes on the way is told, as the narrow
    /// one under a keyboard that is still up.
    @Test func aTurnIsOneChangeOfSize() async throws {
        try await played.painted()
        await played.settle()

        let before = played.sizes.count
        let turn = Turn()

        controller.viewWillTransition(to: CGSize(width: 844, height: 390), with: turn)

        // On the way: the old width with little height, then the new one.
        controller.view.frame = CGRect(x: 0, y: 0, width: 390, height: 120)
        controller.view.layoutIfNeeded()
        await played.settle()
        controller.view.frame = CGRect(x: 0, y: 0, width: 844, height: 120)
        controller.view.layoutIfNeeded()
        await played.settle()

        #expect(played.sizes.count == before)

        turn.end()

        #expect(await played.eventually { played.sizes.count == before + 1 })
        await played.settle()
        #expect(played.sizes.count == before + 1)

        let first = try #require(played.sizes.first)
        let last = try #require(played.sizes.last)

        #expect(last.cols > first.cols)
        #expect(last.rows < first.rows)
    }

    /// A turn with the keyboard up, as the Simulator has it: the surface is laid
    /// out in a size of the way first and then holds no row at all. The view keeps
    /// the frame of the way, which is told to nobody; back in a size that holds a
    /// terminal, the session is told that one, if it is another than it has.
    @Test func aTurnThatEndsInLessThanARowTellsNoSizeOfTheWay() async throws {
        try await played.painted()
        await played.settle()

        let before = played.told
        let turn = Turn()

        controller.viewWillTransition(to: CGSize(width: 844, height: 390), with: turn)

        for size in [CGSize(width: 340, height: 314), CGSize(width: 340, height: 0), CGSize(width: 750, height: 0.33)] {
            controller.view.frame = CGRect(origin: .zero, size: size)
            controller.view.layoutIfNeeded()
        }

        turn.end()
        await played.settle()

        #expect(played.told == before)

        // Turned back, with the size it had: nothing new to tell.
        let back = Turn()

        controller.viewWillTransition(to: CGSize(width: 390, height: 844), with: back)
        played.setHeight(600)
        back.end()
        await played.settle()

        #expect(played.told == before)

        // And a size that holds a terminal is told, also when the view kept it
        // from before the surface held none.
        played.setHeight(0)
        await played.settle()
        played.setHeight(300)

        #expect(await played.eventually { played.sizes.count == before.count + 1 })

        let first = try #require(played.sizes.first)
        let last = try #require(played.sizes.last)

        #expect(last.rows < first.rows)
    }

    // MARK: The view's grid and the session's size

    /// The view's grid and the session's size change together or not at all. A
    /// program has the whole screen and draws only when its size changes; the phone
    /// is turned with the keyboard up, as the Simulator lays the surface out then,
    /// and turned back. The session hears of no size, so nothing is drawn again: the
    /// view must have kept its grid all the way, and show what was drawn.
    @Test func aTurnThatEndsWhereItBeganLeavesTheViewAsTheProgramDrewIt() async throws {
        played.setSize(402, 276)
        shell.attach(for: controller.number)

        let size = try #require(played.sizes.first)

        await played.paint(PlayedShell.wholeScreen(cols: size.cols, rows: size.rows), cols: size.cols, rows: size.rows)
        shell.place(in: controller.number)
        await played.settle()

        let drawn = PlayedShell.drawn(cols: size.cols, rows: size.rows)
        let before = played.told
        let grid = played.grid
        let frame = try #require(played.view).frame.size

        #expect(played.screen == drawn)

        // To landscape: a size of the way, then no room at all under the keyboard.
        var turn = Turn()

        controller.viewWillTransition(to: CGSize(width: 874, height: 402), with: turn)

        for (width, height) in [(340, 314), (340, 0), (490, 0), (750, 0.33)] {
            played.setSize(CGFloat(width), CGFloat(height))
            #expect(played.grid == grid, "at \(width) by \(height)")
        }

        turn.end()
        await played.settle()

        #expect(played.grid == grid)
        #expect(played.told == before)

        // And back.
        turn = Turn()
        controller.viewWillTransition(to: CGSize(width: 402, height: 874), with: turn)

        for (width, height) in [(402, 0), (402, 276)] {
            played.setSize(CGFloat(width), CGFloat(height))
            #expect(played.grid == grid, "at \(width) by \(height)")
        }

        turn.end()
        await played.settle()

        #expect(played.told == before)
        #expect(played.grid == grid)
        #expect(try #require(played.view).frame.size == frame)
        #expect(try #require(played.view).frame.origin == .zero)
        #expect(played.screen == drawn)
    }

    /// Every short change that ends where it began, under a program that draws only
    /// when its size changes: a turn without the keyboard, through the grids of the
    /// way; the keyboard down and up faster than the layout has to stand still; a
    /// height under one row; and the way out of the screen and back. The session is
    /// told nothing, and the view shows what was drawn.
    @Test(arguments: ["a turn", "a quick dip", "less than a row", "the way out"])
    func aShortChangeThatEndsWhereItBeganChangesNothing(movement: String) async throws {
        shell.attach(for: controller.number)

        let size = try #require(played.sizes.first)

        await played.paint(PlayedShell.wholeScreen(cols: size.cols, rows: size.rows), cols: size.cols, rows: size.rows)
        shell.place(in: controller.number)
        await played.settle()

        let drawn = PlayedShell.drawn(cols: size.cols, rows: size.rows)
        let before = played.told
        let grid = played.grid

        #expect(played.screen == drawn)

        switch movement {
        case "a turn":
            let turn = Turn()

            controller.viewWillTransition(to: CGSize(width: 874, height: 402), with: turn)

            for (width, height) in [(340, 595), (381, 545), (459, 452), (611, 282), (750, 136), (611, 282), (390, 600)] {
                played.setSize(CGFloat(width), CGFloat(height))
                try? await Task.sleep(for: .milliseconds(20))
                #expect(played.grid == grid, "at \(width) by \(height)")
            }

            turn.end()

        case "a quick dip":
            played.setHeight(300)
            try? await Task.sleep(for: .milliseconds(40))
            #expect(played.grid == grid)
            played.setHeight(600)

        case "less than a row":
            played.setHeight(5)
            await played.settle()
            #expect(played.grid == grid)
            played.setHeight(600)

        default:
            controller.viewWillDisappear(false)
            played.setHeight(250)
            await played.settle()
            #expect(played.grid == grid)
            played.setHeight(600)
            controller.viewDidAppear(false)
        }

        await played.settle()

        #expect(played.told == before)
        #expect(played.grid == grid)
        #expect(played.screen == drawn)
    }

    /// The same at a shell's prompt, where a resize moves rows into the scrollback
    /// and back: a movement that ends where it began leaves every row where it was.
    @Test func aShortChangeLeavesAShellsScreenAndScrollbackAsTheyWere() async throws {
        try await played.painted()

        played.client.emit(.shellPrinted(Array((1...80).map { "line \($0) with some words that fill more than half of a row\r\n" }.joined().utf8), read: 1))
        await played.settle()

        let before = played.told
        let screen = played.screen
        let offset = try #require(played.view).contentOffset.y

        #expect(screen.count >= 80)

        let turn = Turn()

        controller.viewWillTransition(to: CGSize(width: 874, height: 402), with: turn)

        for (width, height) in [(340, 314), (750, 0.33), (750, 136), (390, 600)] {
            played.setSize(CGFloat(width), CGFloat(height))
        }

        turn.end()
        await played.settle()

        played.setHeight(300)
        try? await Task.sleep(for: .milliseconds(40))
        played.setHeight(600)
        await played.settle()

        #expect(played.told == before)
        #expect(played.screen == screen)
        #expect(try #require(played.view).contentOffset.y == offset)
    }

    /// After a change that stands still, the view's grid is the size the session
    /// was told last, at every step: both changed, once.
    @Test func afterAChangeThatStandsStillTheViewHasTheSizeTheSessionWasTold() async throws {
        try await played.painted()
        await played.settle()

        for (width, height) in [(390, 300), (750, 136), (390, 600), (200, 80)] {
            let told = played.sizes.count

            played.setSize(CGFloat(width), CGFloat(height))

            // Not before the layout stood still.
            #expect(played.sizes.count == told)

            #expect(await played.eventually { played.sizes.count == told + 1 }, "at \(width) by \(height)")
            await played.settle()

            let last = try #require(played.sizes.last)

            #expect(played.sizes.count == told + 1)
            #expect(played.grid == "\(last.cols)x\(last.rows)")
        }
    }

    /// A fresh view is put into its surface while the keyboard it takes over is on
    /// its way back: the surface is higher for a moment than when the view was made.
    /// The view takes no size of that moment, and its session hears of none.
    @Test func aViewPutIntoASurfaceOnItsWayTakesNoSizeOfTheWay() async throws {
        played.setHeight(300)
        shell.attach(for: controller.number)

        let size = try #require(played.sizes.first)

        // The view before it went, and the keyboard with it.
        played.setHeight(600)
        await played.paint("hello", cols: size.cols, rows: size.rows)
        shell.place(in: controller.number)

        #expect(played.grid == "\(size.cols)x\(size.rows)")

        // The fresh view has the keyboard, which comes back before anything stood still.
        try? await Task.sleep(for: .milliseconds(40))
        played.setHeight(300)
        await played.settle()

        #expect(played.sizes.allSatisfy { $0 == size }, "told \(played.told)")
        #expect(played.grid == "\(size.cols)x\(size.rows)")
        #expect(try #require(played.view).frame.origin == .zero)

        // In a surface that stays higher it takes that size, after the stillness.
        played.setHeight(600)
        #expect(await played.eventually { played.sizes.last != size })
        #expect(try #require(played.sizes.last).rows > size.rows)
    }

    /// Back from a second surface with the keyboard up: the first surface is higher
    /// for a moment, until the view has the keyboard again. The view takes no size
    /// of that moment, and the program is not resized twice.
    @Test func aViewThatComesBackFromASecondSurfaceTakesNoSizeOfTheWay() async throws {
        played.setHeight(300)
        try await played.painted("hello")
        await played.settle()

        let before = played.told
        let grid = played.grid
        let second = SurfaceController(terminal: ZuttoStore.live.terminal(for: PlayedShell.tab), style: .standard)

        second.loadViewIfNeeded()
        second.view.frame = CGRect(x: 0, y: 0, width: 390, height: 300)
        second.view.layoutIfNeeded()

        shell.place(in: second.number)
        await played.settle()

        #expect(played.told == before)

        // Without the view the first surface has no keyboard, and its whole height.
        played.setHeight(600)
        await played.settle()

        shell.place(in: controller.number)
        try? await Task.sleep(for: .milliseconds(40))
        played.setHeight(300)
        await played.settle()

        #expect(played.told == before)
        #expect(played.grid == grid)
        #expect(try #require(played.view).frame.origin == .zero)
    }

    /// A tab that attaches while its surface is being turned, or is on its way out,
    /// is told no size of the way before its paint: the fresh view is made in the
    /// size the surface had when it last stood still, and takes the next with it.
    @Test(arguments: ["turning", "leaving"])
    func anAttachDuringAMovementTellsNoSizeOfTheWay(movement: String) async throws {
        // The surface stood still at 390 by 600 before.
        played.setHeight(600)
        await played.settle()

        let turn = Turn()

        if movement == "turning" {
            controller.viewWillTransition(to: CGSize(width: 874, height: 402), with: turn)
        } else {
            controller.viewWillDisappear(false)
        }

        played.setSize(340, 314)
        shell.attach(for: controller.number)

        let first = try #require(played.sizes.first)

        #expect(first.cols > 44 && first.rows > 30, "told \(played.told)")

        await played.paint("hello", cols: first.cols, rows: first.rows)
        shell.place(in: controller.number)
        played.setSize(874, 402)
        await played.settle()

        #expect(played.sizes == [first], "told \(played.told)")

        if movement == "turning" {
            turn.end()
        } else {
            controller.viewDidAppear(false)
        }

        #expect(await played.eventually { played.sizes.count == 2 })
        await played.settle()

        let last = try #require(played.sizes.last)

        #expect(played.sizes.count == 2, "told \(played.told)")
        #expect(last.cols > first.cols && last.rows < first.rows)
        #expect(played.grid == "\(last.cols)x\(last.rows)")
    }

    /// After a hold the first size waits for stillness as any other: a layout that
    /// moved before the hold began, longer ago than a moving layout is waited for,
    /// does not have the first size after it taken at once.
    @Test func afterAHoldTheLayoutHasToStandStillAnew() async throws {
        try await played.painted()
        await played.settle()

        let before = played.sizes.count

        played.setHeight(300)
        try? await Task.sleep(for: .milliseconds(50))
        controller.viewWillDisappear(false)
        try? await Task.sleep(for: .milliseconds(700))
        controller.viewDidAppear(false)
        played.setHeight(400)
        try? await Task.sleep(for: .milliseconds(50))
        played.setHeight(500)

        #expect(played.sizes.count == before)
        #expect(await played.eventually { played.sizes.count == before + 1 })
        await played.settle()

        let first = try #require(played.sizes.first)
        let last = try #require(played.sizes.last)

        #expect(played.sizes.count == before + 1, "told \(played.told)")
        #expect(last.rows < first.rows && last.rows > 25)
    }

    /// Back from another screen with the keyboard up: the engine gives the terminal
    /// the keyboard, and UIKit brings it a moment later. The surface is as high as
    /// without one meanwhile, for longer than a size has to stand still, and its
    /// session is told none of that.
    @Test func aKeyboardOnItsWayHoldsTheSizesUntilItIsShown() async throws {
        try await played.painted()
        await played.settle()

        // With the keyboard up, and then another screen over the surface, with
        // which the keyboard went.
        played.setHeight(300)
        await played.settle()

        let before = played.sizes.count

        controller.viewWillDisappear(false)
        played.setHeight(600)
        await played.settle()
        controller.viewDidAppear(false)
        controller.awaitKeyboard()

        #expect(controller.holdsSizes)
        await played.settle()
        #expect(played.sizes.count == before, "told \(played.told)")

        // The keyboard is there, and UIKit says so.
        played.setHeight(300)
        NotificationCenter.default.post(name: UIResponder.keyboardDidShowNotification, object: nil)

        #expect(!controller.holdsSizes)
        await played.settle()
        #expect(played.sizes.count == before, "told \(played.told)")

        // What changes afterwards is told as ever.
        played.setHeight(400)
        #expect(await played.eventually { played.sizes.count == before + 1 })
    }

    /// A keyboard of which UIKit never says that it is shown does not keep the
    /// terminal from its size for good.
    @Test func aKeyboardThatIsNeverShownIsWaitedForOnlyAWhile() async throws {
        try await played.painted()
        await played.settle()

        let before = played.sizes.count
        let began = ContinuousClock.now

        controller.awaitKeyboard()
        played.setHeight(300)
        await played.settle()

        #expect(controller.holdsSizes)
        #expect(played.sizes.count == before, "told \(played.told)")

        #expect(await played.eventually { played.sizes.count == before + 1 })
        #expect(ContinuousClock.now - began >= SurfaceController.keyboardLimit)
        #expect(!controller.holdsSizes)
    }

    /// A turn whose end UIKit never says does not keep the terminal from its size
    /// for good: it is taken as over after a while, and at once when the surface
    /// did appear.
    @Test(arguments: [false, true])
    func aTurnWhoseEndNeverComesIsOverAfterAWhile(appears: Bool) async throws {
        try await played.painted()
        await played.settle()

        let before = played.sizes.count
        let start = ContinuousClock.now

        controller.viewWillTransition(to: CGSize(width: 874, height: 402), with: Turn())
        played.setSize(874, 402)
        await played.settle()

        #expect(played.sizes.count == before)

        if appears {
            controller.viewDidAppear(false)
        }

        #expect(await played.eventually { played.sizes.count == before + 1 })

        let took = ContinuousClock.now - start

        if appears {
            #expect(took < SurfaceController.turnLimit)
        } else {
            #expect(took >= SurfaceController.turnLimit)
        }


        let first = try #require(played.sizes.first)
        let last = try #require(played.sizes.last)

        #expect(last.cols > first.cols)
    }

    /// While the surface is lower than the view, as when the keyboard comes, the
    /// view keeps its size and its end stays at the surface's end, so that the row
    /// with the cursor stays in sight; in a higher surface it stays at the top.
    @Test func aViewThatWaitsForItsSizeKeepsItsLastRowsInSight() async throws {
        try await played.painted()
        await played.settle()

        let view = try #require(played.view)
        let size = view.frame.size

        played.setHeight(300)

        #expect(view.frame.size == size)
        #expect(view.frame.maxY == 300)

        await played.settle()

        #expect(view.frame.origin == .zero)
        #expect(view.frame.height <= 300)

        let lower = view.frame.size

        played.setHeight(600)

        #expect(view.frame.size == lower)
        #expect(view.frame.origin == .zero)

        await played.settle()

        #expect(view.frame.size == size)
    }

    /// A layout that never stands still, as one that an animation of the screen
    /// keeps moving, does not keep the terminal from its size for good: after a
    /// while it takes the size there is, and so does its session.
    @Test func aLayoutThatNeverStandsStillIsTakenAsItIsAfterAWhile() async throws {
        try await played.painted()
        await played.settle()

        let before = played.sizes.count
        let start = ContinuousClock.now

        // Another height every 40 ms, for a second and a half.
        for step in 0..<38 {
            played.setHeight(CGFloat(300 + 16 * (step % 9)))
            try? await Task.sleep(for: .milliseconds(40))
        }

        let took = ContinuousClock.now - start
        let told = played.sizes.count - before

        #expect(told >= 1, "nothing was told in \(took)")
        #expect(told <= 4, "\(told) sizes were told in \(took)")

        await played.settle()

        let last = try #require(played.sizes.last)

        #expect(played.grid == "\(last.cols)x\(last.rows)")
    }

    // MARK: Style

    /// The surface's style changes while a view waits for its paint: the view that
    /// is put on screen has it, and the session is told the grid of the new font.
    @Test func aStyleThatChangesWhileTheViewWaitsIsApplied() async throws {
        shell.attach(for: controller.number)

        let size = try #require(played.sizes.first)
        var other = TerminalStyle.standard

        other.fontSize = 20
        other.dark.background = .red
        other.light.background = .red
        controller.show(controller.terminal, style: other)

        await played.paint("hello", cols: size.cols, rows: size.rows)
        shell.place(in: controller.number)

        let view = try #require(played.view)

        #expect(view.font.pointSize == 20)
        #expect(view.windowColors?.background == WindowColor(SwiftUI.Color.red.forTheTerminal))
        #expect(await played.eventually { played.sizes.count == 2 })
        #expect(try #require(played.sizes.last).cols < size.cols)
    }

    /// Another font alone tells the session its grid and not its colours again,
    /// which would take back what a program set for itself. Other colours are told.
    @Test func aFontAloneTellsNoColours() async throws {
        try await played.painted("hello")
        await played.settle()

        let before = played.client.calls.count
        var other = TerminalStyle.standard

        other.fontSize = 20
        controller.show(controller.terminal, style: other)
        #expect(await played.eventually { played.client.calls.count > before })
        await played.settle()

        let afterTheFont = Array(played.client.calls.dropFirst(before))

        #expect(afterTheFont.count == 1)
        #expect(afterTheFont.contains { if case .resize = $0 { true } else { false } })

        // The same style again is nothing.
        controller.show(controller.terminal, style: other)
        await played.settle()
        #expect(played.client.calls.count == before + 1)

        other.dark.text = .green
        other.light.text = .green
        controller.show(controller.terminal, style: other)

        #expect(Array(played.client.calls.dropFirst(before + 1)) == [.restyle])
    }
}

/// A change of the screen's size as UIKit hands it to a controller, which ends when
/// the test says.
private final class Turn: NSObject, UIViewControllerTransitionCoordinator {
    private var completions: [(any UIViewControllerTransitionCoordinatorContext) -> Void] = []

    func end() {
        let ended = completions

        completions = []
        ended.forEach { $0(self) }
    }

    func animate(
        alongsideTransition animation: ((any UIViewControllerTransitionCoordinatorContext) -> Void)?,
        completion: ((any UIViewControllerTransitionCoordinatorContext) -> Void)? = nil
    ) -> Bool {
        if let completion {
            completions.append(completion)
        }

        return true
    }

    func animateAlongsideTransition(
        in view: UIView?,
        animation: ((any UIViewControllerTransitionCoordinatorContext) -> Void)?,
        completion: ((any UIViewControllerTransitionCoordinatorContext) -> Void)? = nil
    ) -> Bool {
        animate(alongsideTransition: animation, completion: completion)
    }

    func notifyWhenInteractionChanges(_ handler: @escaping (any UIViewControllerTransitionCoordinatorContext) -> Void) {}

    func notifyWhenInteractionEnds(_ handler: @escaping (any UIViewControllerTransitionCoordinatorContext) -> Void) {}

    var isAnimated: Bool { false }
    var presentationStyle: UIModalPresentationStyle { .none }
    var initiallyInteractive: Bool { false }
    var isInterruptible: Bool { false }
    var isInteractive: Bool { false }
    var isCancelled: Bool { false }
    var transitionDuration: TimeInterval { 0 }
    var percentComplete: CGFloat { 1 }
    var completionVelocity: CGFloat { 0 }
    var completionCurve: UIView.AnimationCurve { .linear }
    var containerView: UIView { UIView() }
    var targetTransform: CGAffineTransform { .identity }

    func viewController(forKey key: UITransitionContextViewControllerKey) -> UIViewController? {
        nil
    }

    func view(forKey key: UITransitionContextViewKey) -> UIView? {
        nil
    }
}

#endif
