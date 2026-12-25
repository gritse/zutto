//
//  PastingFilesTests.swift
//  ZuttoTests
//

import AppKit
import SwiftTerm
import Testing
@testable import Zutto
@testable import ZuttoRelayTestSupport

/// What a paste sends when files are on the pasteboard, read from a pasteboard of the
/// test's own, never the person's.
@MainActor
struct PastingFilesTests {
    private static let screenshot = URL(
        fileURLWithPath: "/Users/me/Desktop/Screenshot 2026-12-08 at 21.32.58.png")

    /// A file as Finder copies it: its URL, and its name as text.
    private static func file(_ url: URL) -> NSPasteboardItem {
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

    /// Runs `body` with a pasteboard of its own that holds `items`, and lets it go.
    private func withPasteboard<T>(
        _ items: [NSPasteboardItem],
        _ body: (NSPasteboard) throws -> T
    ) rethrows -> T {
        let pasteboard = NSPasteboard.withUniqueName()

        defer {
            pasteboard.releaseGlobally()
        }

        pasteboard.clearContents()
        pasteboard.writeObjects(items)

        return try body(pasteboard)
    }

    @Test func aFileIsItsEscapedPathNotItsName() {
        let paste = withPasteboard([Self.file(Self.screenshot)]) { $0.filePaste }

        #expect(paste == .paths(#"/Users/me/Desktop/Screenshot\ 2026-12-08\ at\ 21.32.58.png"#))
    }

    @Test func aPathWithShellSpecialsIsEscaped() {
        let url = URL(fileURLWithPath: "/tmp/it's (a) $test & more.png")
        let paste = withPasteboard([Self.file(url)]) { $0.filePaste }

        #expect(paste == .paths(#"/tmp/it\'s\ \(a\)\ \$test\ \&\ more.png"#))
    }

    @Test func severalFilesAreJoinedWithSpaces() {
        let items = [
            Self.file(URL(fileURLWithPath: "/tmp/one.png")),
            Self.file(URL(fileURLWithPath: "/tmp/two words.png")),
        ]
        let paste = withPasteboard(items) { $0.filePaste }

        #expect(paste == .paths(#"/tmp/one.png /tmp/two\ words.png"#))
    }

    @Test func textBesideAFileIsTakenAsItIs() {
        let items = [Self.text("look at"), Self.file(URL(fileURLWithPath: "/tmp/a b.png"))]
        let paste = withPasteboard(items) { $0.filePaste }

        #expect(paste == .paths(#"look at /tmp/a\ b.png"#))
    }

    // MARK: Names that cannot be pasted

    /// A path with a control character other than a tab is no word of a shell's line,
    /// whatever is written before the character: nothing is pasted for it. A line
    /// break in a name would end the line there, and the rest of the name would be
    /// read as a command of its own.
    @Test(arguments: [
        "/tmp/one\ntwo.txt", "/tmp/one\rtwo.txt", "/tmp/one\u{1B}[31mtwo.txt", "/tmp/a\u{7F}b", "/tmp/a\u{85}b",
        "/tmp/folder\nwith a break/file.txt",
    ])
    func aFileWhoseNameHasAControlCharacterIsRefused(path: String) {
        let paste = withPasteboard([Self.file(URL(fileURLWithPath: path))]) { $0.filePaste }

        #expect(paste == .refused)
    }

    /// A tab is escaped as every blank is, and an accent and a space are pasted as
    /// they always were: the accent as the letter with its mark after it, as the
    /// system says a file's name.
    @Test func aTabAnAccentAndASpaceArePastedAsBefore() {
        let tab = withPasteboard([Self.file(URL(fileURLWithPath: "/tmp/a\tb.txt"))]) { $0.filePaste }
        let accent = withPasteboard([Self.file(URL(fileURLWithPath: "/tmp/zaz\u{F3}\u{142}\u{107} g\u{119}\u{15B}l\u{105}.txt"))]) { $0.filePaste }

        #expect(tab == .paths("/tmp/a\\\tb.txt"))

        guard case .paths(let text) = accent else {
            Issue.record("a name with accents and a space was not pasted")

            return
        }

        #expect(text.precomposedStringWithCanonicalMapping == "/tmp/zaz\u{F3}\u{142}\u{107}\\ g\u{119}\u{15B}l\u{105}.txt")
    }

    /// One such name among several files stops the whole paste: half of what was
    /// copied is not what the person pasted. Text beside it is not pasted either.
    @Test func oneNameThatCannotBePastedRefusesTheOtherFilesToo() {
        // Made anew for each pasteboard: an item belongs to the one it was written to.
        func items() -> [NSPasteboardItem] {
            [
                Self.file(URL(fileURLWithPath: "/tmp/one.png")),
                Self.file(URL(fileURLWithPath: "/tmp/two\nwords.png")),
                Self.text("look at"),
                Self.file(URL(fileURLWithPath: "/tmp/three.png")),
            ]
        }

        #expect(withPasteboard(items()) { $0.filePaste } == .refused)
        #expect(withPasteboard(items().reversed()) { $0.filePaste } == .refused)
    }

    /// Text that is no file's name is the person's own, line breaks and all: it is
    /// pasted beside a file as it always was.
    @Test func textWithALineBreakBesideAFileIsStillPasted() {
        let items = [Self.text("one\ntwo"), Self.file(URL(fileURLWithPath: "/tmp/a.png"))]

        #expect(withPasteboard(items) { $0.filePaste } == .paths("one\ntwo /tmp/a.png"))
    }

    @Test func textAloneIsLeftToTheUsualPaste() {
        #expect(withPasteboard([Self.text("echo hi")]) { $0.filePaste } == nil)
    }

    @Test func aURLThatIsNoFileIsLeftToTheUsualPaste() {
        let item = NSPasteboardItem()

        item.setString("https://example.com/a b", forType: .URL)
        item.setString("https://example.com/a b", forType: .string)

        #expect(withPasteboard([item]) { $0.filePaste } == nil)
    }

    @Test func aWebURLUnderTheFileTypeIsNoFile() {
        let item = NSPasteboardItem()

        item.setString("https://example.com/a.png", forType: .fileURL)
        item.setString("a.png", forType: .string)

        #expect(withPasteboard([item]) { $0.filePaste } == nil)
    }

    @Test func anImageWithNoFileIsLeftToTheUsualPaste() {
        let item = NSPasteboardItem()

        item.setData(Data([0x89, 0x50, 0x4E, 0x47]), forType: .png)

        #expect(withPasteboard([item]) { $0.filePaste } == nil)
    }

    @Test func emptyPasteboardIsLeftToTheUsualPaste() {
        #expect(withPasteboard([]) { $0.filePaste } == nil)
    }

    // MARK: The view

    private func view() -> RelayedTerminalView {
        RelayedTerminalView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
    }

    @Test func viewPastesTheFilesPath() async {
        let view = view()
        var sent: [UInt8] = []

        view.onInput = { sent += $0 }

        let pasted = withPasteboard([Self.file(URL(fileURLWithPath: "/tmp/a b.png"))]) {
            view.pasteFiles(from: $0)
        }

        await waitUntil { !sent.isEmpty }

        #expect(pasted)
        #expect(String(decoding: sent, as: UTF8.self) == #"/tmp/a\ b.png"#)
    }

    @Test func viewBracketsThePathWhenTheProgramAskedForIt() async {
        let view = view()
        var sent: [UInt8] = []

        view.onInput = { sent += $0 }
        view.feed(text: "\u{1B}[?2004h")

        _ = withPasteboard([Self.file(URL(fileURLWithPath: "/tmp/a b.png"))]) {
            view.pasteFiles(from: $0)
        }

        await waitUntil { !sent.isEmpty }

        #expect(String(decoding: sent, as: UTF8.self) == "\u{1B}[200~/tmp/a\\ b.png\u{1B}[201~")
    }

    /// A paste that is refused pastes nothing and beeps, and is a paste all the same:
    /// the view does not go on to the usual paste, which would paste the pasteboard's
    /// text, the file's name with its line break.
    @Test func viewPastesNothingForANameThatCannotBePastedAndNotTheTextInstead() async throws {
        let view = view()
        var sent: [UInt8] = []
        var beeps = 0

        view.onInput = { sent += $0 }

        let pasted = withPasteboard([Self.file(URL(fileURLWithPath: "/tmp/one\necho two"))]) {
            view.pasteFiles(from: $0) { beeps += 1 }
        }

        try await Task.sleep(for: .milliseconds(200))

        #expect(pasted)
        #expect(sent.isEmpty)
        #expect(beeps == 1)

        // Bracketed or not, and with other files beside it.
        view.feed(text: "\u{1B}[?2004h")

        let several = withPasteboard([Self.file(URL(fileURLWithPath: "/tmp/a.png")), Self.file(URL(fileURLWithPath: "/tmp/b\rc.png"))]) {
            view.pasteFiles(from: $0) { beeps += 1 }
        }

        try await Task.sleep(for: .milliseconds(200))

        #expect(several)
        #expect(sent.isEmpty)
        #expect(beeps == 2)
    }

    /// A paste that is taken does not beep.
    @Test func viewDoesNotBeepForAPasteItTakes() async {
        let view = view()
        var sent: [UInt8] = []
        var beeps = 0

        view.onInput = { sent += $0 }

        _ = withPasteboard([Self.file(URL(fileURLWithPath: "/tmp/a\tb.png"))]) {
            view.pasteFiles(from: $0) { beeps += 1 }
        }

        await waitUntil { !sent.isEmpty }

        #expect(String(decoding: sent, as: UTF8.self) == "/tmp/a\\\tb.png")
        #expect(beeps == 0)

        // Nor for text, which is left to the usual paste.
        let pastedText = withPasteboard([Self.text("echo hi")]) {
            view.pasteFiles(from: $0) { beeps += 1 }
        }

        #expect(!pastedText)
        #expect(beeps == 0)
    }

    @Test func viewLeavesTextToTheUsualPaste() {
        let view = view()
        var sent: [UInt8] = []

        view.onInput = { sent += $0 }

        let pasted = withPasteboard([Self.text("echo hi")]) { view.pasteFiles(from: $0) }

        #expect(!pasted)
        #expect(sent.isEmpty)
    }
}
