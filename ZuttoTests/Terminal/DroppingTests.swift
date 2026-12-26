//
//  DroppingTests.swift
//  ZuttoTests
//

import AppKit
import SwiftTerm
import Testing
@testable import Zutto
@testable import ZuttoRelayTestSupport

/// What a terminal does with files and text dropped onto it, in both views. Each drag
/// has a pasteboard of its own, never the person's.
@MainActor
struct DroppingTests {
    enum Kind: CaseIterable {
        case relayed
        case direct
    }

    /// A view with what it sends to its shell, what it hands the window and how often it
    /// beeped.
    private final class Shown {
        let view: any TabTerminal
        private(set) var sent = ""
        private(set) var handed: [ImagePasteTrigger] = []
        private(set) var origins: [ImagePasteOrigin] = []
        private(set) var beeps = 0

        /// Hears what the view that runs its own shell would send there: it has none here.
        private let listener = RelayedTerminalView(frame: .zero)

        init(_ kind: Kind, sendsImages: Bool = false) {
            let frame = CGRect(x: 0, y: 0, width: 800, height: 600)

            switch kind {
            case .relayed:
                let relayed = RelayedTerminalView(frame: frame)

                view = relayed
                relayed.onInput = { [weak self] in self?.sent += String(decoding: $0, as: UTF8.self) }

            case .direct:
                view = ZuttoTerminalView(frame: frame)
                view.terminalDelegate = listener
                listener.onInput = { [weak self] in self?.sent += String(decoding: $0, as: UTF8.self) }
            }

            if sendsImages {
                view.imagesPasted = { [weak self] trigger, origin in
                    self?.handed.append(trigger)
                    self?.origins.append(origin)
                }
            }
        }

        /// Drops the items as AppKit does, and returns whether the view took them.
        func drop(_ items: [NSPasteboardItem]) -> Bool {
            let drag = FakeDrag(items)

            defer {
                drag.end()
            }

            return view.takeDrop(drag) { beeps += 1 }
        }

        /// Waits until something was sent, and a little longer for what should not be.
        func settle() async throws {
            await waitUntil(timeout: .milliseconds(500)) { !self.sent.isEmpty }
            try await Task.sleep(for: .milliseconds(50))
        }
    }

    private static let bracketsPastes = "\u{1B}[?2004h"

    /// A file as Finder drags it: its URL, and its name as text.
    private static func file(_ path: String) -> NSPasteboardItem {
        let url = URL(fileURLWithPath: path)
        let item = NSPasteboardItem()

        item.setString(url.absoluteString, forType: .fileURL)
        item.setString(url.lastPathComponent, forType: .string)

        return item
    }

    private static func text(_ text: String) -> NSPasteboardItem {
        let item = NSPasteboardItem()

        item.setString(text, forType: .string)

        return item
    }

    /// A picture as a browser drags it: its data, and its address when it brings one.
    private static func picture(address: String? = nil) throws -> NSPasteboardItem {
        let item = NSPasteboardItem()

        item.setData(try #require(NSBitmapImageRepSample.png), forType: .png)

        if let address {
            item.setString(address, forType: .string)
        }

        return item
    }

    // MARK: While dragging

    @Test(arguments: Kind.allCases)
    func aViewHearsOfFilesAndTextAlone(kind: Kind) {
        #expect(Set(Shown(kind).view.registeredDraggedTypes) == [.fileURL, .string])
    }

    @Test(arguments: Kind.allCases)
    func filesAndTextWouldBeCopiedTheWholeWay(kind: Kind) {
        let view = Shown(kind).view

        for items in [[Self.file("/tmp/a.png")], [Self.text("hello")]] {
            let drag = FakeDrag(items)

            #expect(view.draggingEntered(drag) == .copy)
            #expect(view.draggingUpdated(drag) == .copy)

            drag.end()
        }
    }

    @Test(arguments: Kind.allCases)
    func aDragOfAnotherTypeIsRefused(kind: Kind) throws {
        let view = Shown(kind).view
        let tab = NSPasteboardItem()

        tab.setData(Data("{}".utf8), forType: NSPasteboard.PasteboardType("com.secfolder.Zutto.tab"))

        for items in [[tab], [try Self.picture()]] {
            let drag = FakeDrag(items)

            #expect(view.draggingEntered(drag) == [])
            #expect(view.draggingUpdated(drag) == [])

            drag.end()
        }
    }

    /// ⌘ held during a drag from Finder leaves only a move, and let go of again a copy.
    @Test(arguments: Kind.allCases)
    func aSourceThatAllowsNoCopyIsRefusedWhileItDoesNot(kind: Kind) {
        let view = Shown(kind).view
        let drag = FakeDrag([Self.file("/tmp/a.png")], allowing: .move)

        defer {
            drag.end()
        }

        #expect(view.draggingEntered(drag) == [])

        drag.draggingSourceOperationMask = [.copy, .move]

        #expect(view.draggingUpdated(drag) == .copy)

        drag.draggingSourceOperationMask = .move

        #expect(view.draggingUpdated(drag) == [])
    }

    /// The pointer is AppKit's own for a copy, set again as the drag goes on, as macOS
    /// takes it away when it brings the app to the front. Where a drop is refused the
    /// pointer is left to AppKit.
    @Test(arguments: Kind.allCases)
    func thePointerSaysCopyWhileTheDragGoesOn(kind: Kind) {
        let view = Shown(kind).view
        let drag = FakeDrag([Self.file("/tmp/a.png")], allowing: .move)

        defer {
            drag.end()
            NSCursor.arrow.set()
        }

        NSCursor.arrow.set()

        #expect(view.draggingUpdated(drag) == [])
        #expect(NSCursor.current == .arrow)

        drag.draggingSourceOperationMask = .copy

        #expect(view.draggingUpdated(drag) == .copy)
        #expect(NSCursor.current == .dragCopy)
    }

    // MARK: While the terminal takes nothing

    /// What is pasted into a tab that waits for its machine is lost, so there is no plus
    /// sign, and a drop is not taken either when the tab began to wait after it was shown.
    @Test(arguments: [true, false])
    func aTabThatWaitsForItsMachineTakesNoDrop(sendsImages: Bool) async throws {
        let shown = Shown(.relayed, sendsImages: sendsImages)
        let relayed = try #require(shown.view as? RelayedTerminalView)
        let window = Self.window(with: relayed)
        let drag = FakeDrag([Self.file("/tmp/one.png")])

        defer {
            drag.end()
        }

        #expect(relayed.draggingEntered(drag) == .copy)

        relayed.refusesTyping = true

        #expect(relayed.draggingUpdated(drag) == [])
        #expect(!relayed.performDragOperation(drag))
        #expect(!shown.drop([Self.text("hello")]))

        try await shown.settle()

        #expect(shown.handed.isEmpty)
        #expect(shown.sent.isEmpty)
        #expect(shown.beeps == 0)
        #expect(window.firstResponder !== relayed)

        relayed.refusesTyping = false

        #expect(relayed.draggingUpdated(drag) == .copy)
        #expect(relayed.performDragOperation(drag))
    }

    /// A window that says it has a sheet, without one on the screen.
    private final class SheetedWindow: NSWindow {
        var shownSheet: NSWindow?

        override var attachedSheet: NSWindow? {
            shownSheet
        }
    }

    @Test(arguments: Kind.allCases)
    func aTerminalBehindASheetTakesNoDrop(kind: Kind) async throws {
        let shown = Shown(kind, sendsImages: true)
        let window = SheetedWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 600), styleMask: .titled, backing: .buffered, defer: true)
        let drag = FakeDrag([Self.file("/tmp/one.png")])

        defer {
            drag.end()
        }

        shown.view.takesKeyboardOnArrival = { false }
        window.contentView?.addSubview(shown.view)
        window.shownSheet = NSWindow(contentRect: .zero, styleMask: .titled, backing: .buffered, defer: true)

        #expect(shown.view.draggingEntered(drag) == [])
        #expect(!shown.view.performDragOperation(drag))
        #expect(!shown.drop([Self.text("hello")]))

        try await shown.settle()

        #expect(shown.handed.isEmpty)
        #expect(shown.sent.isEmpty)
        #expect(window.firstResponder !== shown.view)

        window.shownSheet = nil

        #expect(shown.view.draggingUpdated(drag) == .copy)
        #expect(shown.view.performDragOperation(drag))
        #expect(shown.handed == [.files(["/tmp/one.png"])])
    }

    // MARK: Images for another machine

    /// By AppKit's own method, as in the app.
    @Test(arguments: Kind.allCases)
    func imagesAreHandedToTheWindowAndNotPasted(kind: Kind) async throws {
        let shown = Shown(kind, sendsImages: true)
        let drag = FakeDrag([Self.file("/tmp/one.png"), Self.file("/tmp/two words.JPG")])

        defer {
            drag.end()
        }

        #expect(shown.view.performDragOperation(drag))

        try await shown.settle()

        #expect(shown.handed == [.files(["/tmp/one.png", "/tmp/two words.JPG"])])
        #expect(shown.origins == [.drop])
        #expect(shown.sent.isEmpty)
    }

    @Test(arguments: Kind.allCases)
    func imagesAreTheirPathsWhereNoneAreSent(kind: Kind) async throws {
        let shown = Shown(kind)

        #expect(shown.drop([Self.file("/tmp/one.png"), Self.file("/tmp/two words.png")]))

        try await shown.settle()

        #expect(shown.sent == #"/tmp/one.png /tmp/two\ words.png"#)
    }

    @Test(arguments: Kind.allCases, [true, false])
    func aFileOfAnotherKindAmongImagesPastesThePaths(kind: Kind, sendsImages: Bool) async throws {
        let shown = Shown(kind, sendsImages: sendsImages)

        #expect(shown.drop([Self.file("/tmp/one.png"), Self.file("/tmp/notes.txt")]))

        try await shown.settle()

        #expect(shown.handed.isEmpty)
        #expect(shown.sent == "/tmp/one.png /tmp/notes.txt")
    }

    /// Its picture is never sent, as that would be read from the clipboard later: the
    /// window is handed nothing, and the address it brings is pasted.
    @Test(arguments: Kind.allCases)
    func aPictureWithoutAFileIsTheTextItBrings(kind: Kind) async throws {
        let shown = Shown(kind, sendsImages: true)

        #expect(shown.drop([try Self.picture(address: "https://example.com/cat.png")]))

        try await shown.settle()

        #expect(shown.handed.isEmpty)
        #expect(shown.sent == "https://example.com/cat.png")
    }

    @Test(arguments: Kind.allCases)
    func aPictureWithNeitherAFileNorTextIsNotTaken(kind: Kind) async throws {
        let shown = Shown(kind, sendsImages: true)

        #expect(!shown.drop([try Self.picture()]))

        try await shown.settle()

        #expect(shown.handed.isEmpty)
        #expect(shown.sent.isEmpty)
        #expect(shown.beeps == 0)
    }

    // MARK: Files

    @Test(arguments: Kind.allCases)
    func aNameWithSpacesIsEscapedAndBracketedWhereTheProgramAskedForIt(kind: Kind) async throws {
        let shown = Shown(kind)

        shown.view.feed(text: Self.bracketsPastes)

        #expect(shown.drop([Self.file("/tmp/a b.txt")]))

        try await shown.settle()

        #expect(shown.sent == "\u{1B}[200~/tmp/a\\ b.txt\u{1B}[201~")
    }

    /// The name is not pasted as text in its place either.
    @Test(arguments: Kind.allCases)
    func aNameWithALineBreakIsRefusedWithABeep(kind: Kind) async throws {
        let shown = Shown(kind)

        #expect(shown.drop([Self.file("/tmp/one\necho two")]))

        try await shown.settle()

        #expect(shown.sent.isEmpty)
        #expect(shown.beeps == 1)
    }

    // MARK: Text

    @Test(arguments: Kind.allCases)
    func aLineOfTextIsPasted(kind: Kind) async throws {
        let shown = Shown(kind)

        #expect(shown.drop([Self.text("echo hi")]))

        try await shown.settle()

        #expect(shown.sent == "echo hi")
        #expect(shown.beeps == 0)
    }

    /// Return is what a line break of a paste is sent as, unless the program asked for
    /// brackets, in which it is kept from running a line by itself.
    @Test(arguments: Kind.allCases)
    func severalLinesArePastedAsOnePaste(kind: Kind) async throws {
        let plain = Shown(kind)

        #expect(plain.drop([Self.text("one\ntwo")]))

        try await plain.settle()

        #expect(plain.sent.split(whereSeparator: \.isNewline) == ["one", "two"])

        let bracketed = Shown(kind)

        bracketed.view.feed(text: Self.bracketsPastes)

        #expect(bracketed.drop([Self.text("one\ntwo")]))

        try await bracketed.settle()

        #expect(bracketed.sent.hasPrefix("\u{1B}[200~one"))
        #expect(bracketed.sent.hasSuffix("two\u{1B}[201~"))
    }

    // MARK: ⌘V

    /// A view's `paste(_:)` hands the clipboard here. A picture without a file, a
    /// screenshot, is sent on ⌘V and never by a drop, so the one must not pass for the other.
    @Test(arguments: Kind.allCases)
    func aPasteSendsAPictureAsCommandVDoes(kind: Kind) throws {
        let shown = Shown(kind, sendsImages: true)
        let clipboard = NSPasteboard.withUniqueName()

        defer {
            clipboard.releaseGlobally()
        }

        clipboard.clearContents()
        clipboard.writeObjects([try Self.picture()])

        #expect(shown.view.takePaste(from: clipboard))
        #expect(shown.handed == [.picture])
        #expect(shown.origins == [.commandV])
    }

    // MARK: The keyboard

    /// A window no one sees, with the view in it, which did not take the keyboard.
    private static func window(with view: any TabTerminal) -> NSWindow {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 600), styleMask: .titled, backing: .buffered, defer: true)

        view.takesKeyboardOnArrival = { false }
        window.contentView?.addSubview(view)

        return window
    }

    @Test(arguments: Kind.allCases)
    func theViewTakesTheKeyboardWithADropItTakes(kind: Kind) throws {
        let shown = Shown(kind)
        let window = Self.window(with: shown.view)
        var taken = 0

        shown.view.keyboardTaken = { taken += 1 }

        #expect(window.firstResponder !== shown.view)

        // Nothing it takes: the keyboard stays where it is.
        #expect(!shown.drop([try Self.picture()]))
        #expect(window.firstResponder !== shown.view)
        #expect(taken == 0)

        #expect(shown.drop([Self.text("hello")]))
        #expect(window.firstResponder === shown.view)
        #expect(taken == 1)
    }

    /// Also for images, whose paths come only later.
    @Test func theViewTakesTheKeyboardWithImagesItSends() {
        let shown = Shown(.relayed, sendsImages: true)
        let window = Self.window(with: shown.view)

        #expect(shown.drop([Self.file("/tmp/one.png")]))
        #expect(window.firstResponder === shown.view)
    }
}
