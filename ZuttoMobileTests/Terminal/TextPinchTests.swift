//
//  TextPinchTests.swift
//  ZuttoMobileTests
//

import SwiftUI
import Testing
import UIKit
@testable import ZuttoEngine
@testable import ZuttoMobile
@testable import ZuttoTerminal

/// A pinch over a terminal: the text in steps of whole points, and one size for the program.
@MainActor
@Suite(.timeLimit(.minutes(1)), .serialized)
struct TextPinchTests {
    /// The sizes the text has as the fingers go to these scales, one after the other.
    private func sizes(from base: Int = 13, at scales: Double...) -> [Int] {
        var pinch = TextPinch(from: base, within: 9...24)

        return scales.map { scale in
            let before = pinch.size
            let isAnother = pinch.move(to: scale)

            #expect(isAnother == (pinch.size != before))

            return pinch.size
        }
    }

    /// Counted from where the fingers left the room they may drift in, so that the first step is one point.
    @Test func textGoesInWholePointsBetweenItsLimits() {
        #expect(sizes(at: 1.11, 1.15, 1.2, 1.7) == [13, 14, 14, 20])
        #expect(sizes(at: 0.89, 0.85, 0.7) == [13, 12, 10])
        #expect(sizes(at: 40, 0.01, 1.1) == [24, 9, 13])
        #expect(sizes(from: 24, at: 1.5) == [24])
    }

    /// Two fingers that scroll drift a little, and must not change the text of every tab.
    @Test(arguments: [9, 13, 24])
    func fingersThatDriftChangeNothing(base: Int) {
        #expect(sizes(from: base, at: 1.02, 0.97, 1.08, 0.91, 1.1, 0.9) == Array(repeating: base, count: 6))
    }

    /// A terminal in the size the store keeps, as the terminal's screen has it.
    private struct Screen: View {
        @Environment(ZuttoStore.self) private var store

        let terminal: TabTerminal
        let canPinch: Bool

        var body: some View {
            TerminalSurface(terminal, style: .standard.sized(store.terminalTextSize), onTextSize: canPinch ? { store.terminalTextSize = $0 } : nil)
                .frame(width: 390, height: 500)
        }
    }

    private func shown(cover: TerminalCover? = nil, canPinch: Bool = true) async throws -> (screen: HostedScreen, store: ZuttoStore, terminal: TabTerminal) {
        let store = ZuttoStore.preview()
        let tab = try #require(store.machines.first?.workspaces?.first?.tabs.last)
        let terminal = store.terminal(for: tab.id)
        let screen = try HostedScreen(Screen(terminal: terminal, canPinch: canPinch).environment(store))

        #expect(await eventually { terminal.hasPicture && screen.view(PhoneTerminalView.self)?.window != nil })
        try await Task.sleep(for: .milliseconds(500))

        return (screen, store, terminal)
    }

    @Test func theProgramIsToldOneSizeWhenTheFingersAreLifted() async throws {
        let (screen, store, terminal) = try await shown()

        defer { screen.close() }

        let controller = try #require(Surfaces.controller(showing: terminal))
        let view = try #require(screen.view(PhoneTerminalView.self))
        let session = try #require(store.played?.tabs.client(of: terminal.id))
        let resizes = session.resizes
        let frame = view.frame
        let cell = view.cellSize

        controller.beginPinch()

        for step in 1...20 {
            controller.movePinch(to: 1 + Double(step) * 0.035)
        }

        // It is only drawn larger.
        #expect(!CATransform3DIsIdentity(controller.view.layer.sublayerTransform))
        #expect(controller.style.fontSize == 13)
        #expect(view.cellSize == cell)
        #expect(view.frame == frame)
        #expect(session.resizes == resizes)
        #expect(store.terminalTextSize == 13)

        controller.endPinch(taking: true)

        #expect(CATransform3DIsIdentity(controller.view.layer.sublayerTransform))
        #expect(controller.style.fontSize == 20)
        #expect(store.terminalTextSize == 20)

        let larger = view.cellSize

        #expect(larger.height > cell.height * 1.3)

        try await Task.sleep(for: .seconds(1))
        #expect(view.cellSize == larger)
        #expect(session.resizes == resizes + 1)

        // Back to what it was, from the menu.
        store.terminalTextSize = ZuttoStore.standardTerminalTextSize
        #expect(await eventually { view.cellSize == cell && session.resizes == resizes + 2 })
    }

    /// The terminal draws its new font a frame later: the pinch's last picture is over it until then, and the old size
    /// is not seen in between.
    @Test func theLastPictureStaysUntilTheTerminalHasDrawn() async throws {
        let (screen, _, terminal) = try await shown()

        defer { screen.close() }

        let controller = try #require(Surfaces.controller(showing: terminal))

        controller.beginPinch()
        controller.movePinch(to: 1.5)
        controller.endPinch(taking: true)

        let end = try #require(controller.endOfPinch)

        #expect(controller.view.subviews.last === end)
        #expect(end.frame == controller.view.bounds)
        #expect(!end.isUserInteractionEnabled)
        #expect(await eventually { controller.endOfPinch == nil && end.superview == nil })

        // Another pinch does not begin under it.
        controller.beginPinch()
        controller.movePinch(to: 0.7)
        controller.endPinch(taking: true)
        #expect(controller.endOfPinch != nil)
        controller.beginPinch()
        #expect(controller.endOfPinch == nil)

        // One that changes nothing leaves the terminal as it is.
        controller.endPinch(taking: true)
        #expect(controller.endOfPinch == nil)
    }

    /// Notes that it was ended, as the library's own for the mouse and for marked text are.
    private final class Pan: UIPanGestureRecognizer {
        private(set) var ends = 0

        override var isEnabled: Bool {
            didSet {
                if oldValue, !isEnabled {
                    ends += 1
                }
            }
        }
    }

    /// A finger that moved before the second came down has begun something: a program that reads the mouse would be
    /// sent wheel steps under the pinch.
    @Test func whatTheFirstFingerBeganEnds() async throws {
        let (screen, _, terminal) = try await shown()

        defer { screen.close() }

        let controller = try #require(Surfaces.controller(showing: terminal))
        let view = try #require(screen.view(PhoneTerminalView.self))
        let pan = Pan()
        let unused = Pan()

        unused.isEnabled = false
        view.addGestureRecognizer(pan)
        view.addGestureRecognizer(unused)

        let before = unused.ends

        // Two fingers that scroll drift a little, and go on scrolling.
        controller.beginPinch()
        controller.movePinch(to: 1.08)
        #expect(pan.ends == 0)

        controller.movePinch(to: 1.12)
        controller.movePinch(to: 1.5)

        #expect(pan.ends == 1 && pan.isEnabled)
        #expect(unused.ends == before && !unused.isEnabled)
        #expect(view.panGestureRecognizer.isEnabled)
        controller.endPinch(taking: false)
    }

    /// The tab is left before the end of the pinch is said.
    @Test func aPinchEndsWithTheSurface() async throws {
        let (screen, store, terminal) = try await shown()
        let controller = try #require(Surfaces.controller(showing: terminal))

        controller.beginPinch()
        controller.movePinch(to: 1.5)
        screen.close()

        #expect(await eventually { controller.pinch == nil })
        #expect(store.terminalTextSize == 13)
    }

    /// The system took it away, as for a call.
    @Test func aPinchThatIsTakenAwayChangesNothing() async throws {
        let (screen, store, terminal) = try await shown()

        defer { screen.close() }

        let controller = try #require(Surfaces.controller(showing: terminal))

        controller.beginPinch()
        controller.movePinch(to: 1.5)
        controller.endPinch(taking: false)

        #expect(CATransform3DIsIdentity(controller.view.layer.sublayerTransform))
        #expect(store.terminalTextSize == 13)
        #expect(!controller.holdsSizes)
    }

    @Test func thereIsNoPinchUnderANoticeNorWhereNobodyKeepsTheSize() async throws {
        let (screen, store, terminal) = try await shown()

        defer { screen.close() }

        let controller = try #require(Surfaces.controller(showing: terminal))

        #expect(controller.canPinch)
        store.director?.showElsewhere(terminal.id)
        #expect(await eventually { terminal.cover == .shownElsewhere })
        #expect(!controller.canPinch)

        controller.beginPinch()
        controller.movePinch(to: 1.5)
        #expect(controller.pinch == nil)

        let (other, _, plain) = try await shown(canPinch: false)

        defer { other.close() }

        #expect(try #require(Surfaces.controller(showing: plain)).canPinch == false)
    }
}
