//
//  PastingFilesTests.swift
//  HangarTests
//

import AppKit
import SwiftTerm
import Testing
@testable import Hangar
@testable import HangarRelayTestSupport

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
        let text = withPasteboard([Self.file(Self.screenshot)]) { $0.filePathsText }

        #expect(text == #"/Users/me/Desktop/Screenshot\ 2026-12-08\ at\ 21.32.58.png"#)
    }

    @Test func aPathWithShellSpecialsIsEscaped() {
        let url = URL(fileURLWithPath: "/tmp/it's (a) $test & more.png")
        let text = withPasteboard([Self.file(url)]) { $0.filePathsText }

        #expect(text == #"/tmp/it\'s\ \(a\)\ \$test\ \&\ more.png"#)
    }

    @Test func severalFilesAreJoinedWithSpaces() {
        let items = [
            Self.file(URL(fileURLWithPath: "/tmp/one.png")),
            Self.file(URL(fileURLWithPath: "/tmp/two words.png")),
        ]
        let text = withPasteboard(items) { $0.filePathsText }

        #expect(text == #"/tmp/one.png /tmp/two\ words.png"#)
    }

    @Test func textBesideAFileIsTakenAsItIs() {
        let items = [Self.text("look at"), Self.file(URL(fileURLWithPath: "/tmp/a b.png"))]
        let text = withPasteboard(items) { $0.filePathsText }

        #expect(text == #"look at /tmp/a\ b.png"#)
    }

    @Test func textAloneIsLeftToTheUsualPaste() {
        #expect(withPasteboard([Self.text("echo hi")]) { $0.filePathsText } == nil)
    }

    @Test func aURLThatIsNoFileIsLeftToTheUsualPaste() {
        let item = NSPasteboardItem()

        item.setString("https://example.com/a b", forType: .URL)
        item.setString("https://example.com/a b", forType: .string)

        #expect(withPasteboard([item]) { $0.filePathsText } == nil)
    }

    @Test func aWebURLUnderTheFileTypeIsNoFile() {
        let item = NSPasteboardItem()

        item.setString("https://example.com/a.png", forType: .fileURL)
        item.setString("a.png", forType: .string)

        #expect(withPasteboard([item]) { $0.filePathsText } == nil)
    }

    @Test func anImageWithNoFileIsLeftToTheUsualPaste() {
        let item = NSPasteboardItem()

        item.setData(Data([0x89, 0x50, 0x4E, 0x47]), forType: .png)

        #expect(withPasteboard([item]) { $0.filePathsText } == nil)
    }

    @Test func emptyPasteboardIsLeftToTheUsualPaste() {
        #expect(withPasteboard([]) { $0.filePathsText } == nil)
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

    @Test func viewLeavesTextToTheUsualPaste() {
        let view = view()
        var sent: [UInt8] = []

        view.onInput = { sent += $0 }

        let pasted = withPasteboard([Self.text("echo hi")]) { view.pasteFiles(from: $0) }

        #expect(!pasted)
        #expect(sent.isEmpty)
    }
}
