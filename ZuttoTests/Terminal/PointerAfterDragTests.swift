//
//  PointerAfterDragTests.swift
//  ZuttoTests
//

import AppKit
import SwiftTerm
import Testing
@testable import Zutto

/// After a drag the app may take the I-beam for its current pointer while macOS shows the
/// arrow. A terminal sets only a pointer that is not the current one, so the current one
/// is made the arrow first.
@MainActor
struct PointerAfterDragTests {
    /// A window that says where the pointer is, without the person's.
    private final class PointedWindow: NSWindow {
        var pointer = NSPoint.zero

        override var mouseLocationOutsideOfEventStream: NSPoint {
            pointer
        }
    }

    private static let start = ContinuousClock.now
    private static let overTheView = NSPoint(x: 100, y: 100)
    private static let besideTheView = NSPoint(x: 300, y: 100)

    /// The left half of it is for a view.
    private let window = PointedWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 200), styleMask: .borderless, backing: .buffered, defer: true)

    private func show(_ view: NSView) {
        view.frame = NSRect(x: 0, y: 0, width: 200, height: 200)
        window.contentView?.addSubview(view)
        window.pointer = Self.overTheView
    }

    /// The pointer that is current once `ask` was done, when the I-beam was before.
    private func current(after ask: () -> Void) -> NSCursor {
        NSCursor.iBeam.set()
        ask()

        defer {
            NSCursor.arrow.set()
        }

        return .current
    }

    @Test func withoutADragThePointerIsLeftAlone() {
        let view = NSView()
        var pointer = PointerAfterDrag()

        show(view)

        #expect(current { pointer.pointerAsked(by: view, at: Self.start) } == .iBeam)
    }

    /// macOS's arrow may still come after the first times.
    @Test func thePointerIsSetAnewUntilOnceAfterMacOSIsDone() {
        let view = NSView()
        var pointer = PointerAfterDrag()

        show(view)
        pointer.dragEnded(at: Self.start)

        #expect(current { pointer.pointerAsked(by: view, at: Self.start) } == .arrow)
        #expect(current { pointer.pointerAsked(by: view, at: Self.start + .milliseconds(12)) } == .arrow)
        #expect(current { pointer.pointerAsked(by: view, at: Self.start + .seconds(3)) } == .arrow)
        #expect(current { pointer.pointerAsked(by: view, at: Self.start + .seconds(4)) } == .iBeam)
    }

    /// Elsewhere the pointer is another view's, as the find field's I-beam, and the end of
    /// the drag is kept until the pointer is over the terminal.
    @Test func thePointerIsLeftAloneWhileItIsElsewhere() {
        let view = NSView()
        var pointer = PointerAfterDrag()

        show(view)
        pointer.dragEnded(at: Self.start)
        window.pointer = Self.besideTheView

        #expect(current { pointer.pointerAsked(by: view, at: Self.start) } == .iBeam)
        #expect(current { pointer.pointerAsked(by: view, at: Self.start + .seconds(3)) } == .iBeam)

        window.pointer = Self.overTheView

        #expect(current { pointer.pointerAsked(by: view, at: Self.start + .seconds(60)) } == .arrow)
        #expect(current { pointer.pointerAsked(by: view, at: Self.start + .seconds(61)) } == .iBeam)
    }

    /// Both views tell of a drag's end, also of one that was refused or ended elsewhere,
    /// and the pointer they answer is SwiftTerm's, wherever the pointer is.
    @Test(arguments: [true, false])
    func aViewSetsItsPointerAnewAfterADrag(isRelayed: Bool) {
        let view: any TabTerminal = isRelayed ? RelayedTerminalView(frame: .zero) : ZuttoTerminalView(frame: .zero)
        let drag = FakeDrag([])
        var answers: [NSCursor] = []

        defer {
            drag.end()
        }

        view.takesKeyboardOnArrival = { false }
        show(view)

        #expect(current { answers.append(view.pointerCursor(modifiers: [])) } == .iBeam)

        view.draggingEnded(drag)
        window.pointer = Self.besideTheView

        #expect(current { answers.append(view.pointerCursor(modifiers: [])) } == .iBeam)

        window.pointer = Self.overTheView

        #expect(current { answers.append(view.pointerCursor(modifiers: [])) } == .arrow)
        #expect(answers == [.iBeam, .iBeam, .iBeam])
    }
}
