//
//  ImagePasteTriggerTests.swift
//  ZuttoTests
//

import AppKit
import Testing
@testable import Zutto

/// Which pastes send images to a tab's machine, and what the pasteboard is read as for
/// that: a pasteboard of the test's own, never the person's.
@MainActor
struct ImagePasteTriggerTests {
    private static let shot = "/Users/me/Desktop/Screenshot 2026-12-08 at 21.32.58.png"
    private static let photo = "/Users/me/Pictures/photo.JPEG"
    private static let notes = "/Users/me/notes.txt"

    private static func files(_ paths: String?..., text: Bool = true) -> PasteboardContents {
        PasteboardContents(files: paths, hasPicture: false, hasText: text)
    }

    private static let pictureOnly = PasteboardContents(files: [nil], hasPicture: true, hasText: false)
    private static let pictureAndText = PasteboardContents(files: [nil], hasPicture: true, hasText: true)
    private static let textOnly = PasteboardContents(files: [nil], hasPicture: false, hasText: true)

    // On this Mac nothing is ever sent.

    @Test(arguments: [ImagePasteOrigin.commandV, .controlV, .drop])
    func aTabOnThisMacSendsNothing(origin: ImagePasteOrigin) {
        for contents in [Self.files(Self.shot), Self.pictureOnly, Self.pictureAndText, Self.textOnly] {
            #expect(ImagePasteTrigger.decide(origin, contents: contents, onAnotherMachine: false) == nil)
        }
    }

    // Files.

    @Test(arguments: [ImagePasteOrigin.commandV, .controlV, .drop])
    func imageFilesAreSentWhateverThePasteCameFrom(origin: ImagePasteOrigin) {
        #expect(ImagePasteTrigger.decide(origin, contents: Self.files(Self.shot, Self.photo), onAnotherMachine: true) == .files([Self.shot, Self.photo]))
    }

    @Test(arguments: [ImagePasteOrigin.commandV, .controlV, .drop])
    func aFileOfAnotherKindAmongThemSendsNothing(origin: ImagePasteOrigin) {
        #expect(ImagePasteTrigger.decide(origin, contents: Self.files(Self.shot, Self.notes), onAnotherMachine: true) == nil)
        #expect(ImagePasteTrigger.decide(origin, contents: Self.files(Self.notes), onAnotherMachine: true) == nil)
    }

    @Test func anItemWithoutAFileBesideImageFilesSendsNothing() {
        #expect(ImagePasteTrigger.decide(.commandV, contents: Self.files(Self.shot, nil), onAnotherMachine: true) == nil)
    }

    @Test func theKindsSentAreThoseClaudeCodeAttaches() {
        for path in ["/a.png", "/a.PNG", "/a.jpg", "/a.jpeg", "/a.gif", "/a.webp"] {
            #expect(PastedImage.isImageFile(path))
        }

        for path in ["/a.heic", "/a.bmp", "/a.tiff", "/a.pdf", "/png"] {
            #expect(!PastedImage.isImageFile(path))
        }
    }

    // A picture without a file.

    @Test func commandVSendsAPictureWhenThereIsNoText() {
        #expect(ImagePasteTrigger.decide(.commandV, contents: Self.pictureOnly, onAnotherMachine: true) == .picture)
    }

    @Test func commandVPastesTheTextWhenThereIsSome() {
        #expect(ImagePasteTrigger.decide(.commandV, contents: Self.pictureAndText, onAnotherMachine: true) == nil)
    }

    @Test func controlVSendsAPictureTextOrNot() {
        #expect(ImagePasteTrigger.decide(.controlV, contents: Self.pictureOnly, onAnotherMachine: true) == .picture)
        #expect(ImagePasteTrigger.decide(.controlV, contents: Self.pictureAndText, onAnotherMachine: true) == .picture)
    }

    /// The picture would be read from the clipboard, which is not where a drag has it.
    @Test func aDropNeverSendsAPicture() {
        #expect(ImagePasteTrigger.decide(.drop, contents: Self.pictureOnly, onAnotherMachine: true) == nil)
        #expect(ImagePasteTrigger.decide(.drop, contents: Self.pictureAndText, onAnotherMachine: true) == nil)
    }

    @Test(arguments: [ImagePasteOrigin.commandV, .controlV, .drop])
    func textAloneSendsNothingAndControlVGoesToTheProgram(origin: ImagePasteOrigin) {
        #expect(ImagePasteTrigger.decide(origin, contents: Self.textOnly, onAnotherMachine: true) == nil)
        #expect(ImagePasteTrigger.decide(origin, contents: PasteboardContents(), onAnotherMachine: true) == nil)
    }

    // What the pasteboard is read as.

    private func withPasteboard<T>(_ items: [NSPasteboardItem], _ body: (NSPasteboard) throws -> T) rethrows -> T {
        let pasteboard = NSPasteboard.withUniqueName()

        defer {
            pasteboard.releaseGlobally()
        }

        pasteboard.clearContents()
        pasteboard.writeObjects(items)

        return try body(pasteboard)
    }

    private static func file(_ path: String) -> NSPasteboardItem {
        let item = NSPasteboardItem()

        item.setString(URL(fileURLWithPath: path).absoluteString, forType: .fileURL)
        item.setString(URL(fileURLWithPath: path).lastPathComponent, forType: .string)

        return item
    }

    private static func picture(_ type: NSPasteboard.PasteboardType) -> NSPasteboardItem {
        let item = NSPasteboardItem()

        if let data = type == .png ? NSBitmapImageRepSample.png : NSBitmapImageRepSample.tiff {
            item.setData(data, forType: type)
        }

        return item
    }

    @Test func aFileCopiedInFinderIsReadAsItsPathWithItsName() {
        let contents = withPasteboard([Self.file(Self.shot)]) { $0.imagePasteContents }

        #expect(contents == PasteboardContents(files: [Self.shot], hasPicture: false, hasText: true))
    }

    @Test func aScreenshotOnTheClipboardIsAPictureWithoutTextAndReadAsPNG() {
        let (contents, picture) = withPasteboard([Self.picture(.png)]) { ($0.imagePasteContents, $0.picture) }

        #expect(contents == PasteboardContents(files: [nil], hasPicture: true, hasText: false))
        #expect(picture == NSBitmapImageRepSample.png.map(PastedImage.png))
    }

    @Test func aTIFFPictureIsReadAsTIFFToBeMadePNGLater() {
        let picture = withPasteboard([Self.picture(.tiff)]) { $0.picture }

        #expect(picture == NSBitmapImageRepSample.tiff.map(PastedImage.tiff))
    }

    @Test func textIsNoPicture() {
        let item = NSPasteboardItem()

        item.setString("hello", forType: .string)

        let (contents, picture) = withPasteboard([item]) { ($0.imagePasteContents, $0.picture) }

        #expect(contents == PasteboardContents(files: [nil], hasPicture: false, hasText: true))
        #expect(picture == nil)
    }

    // The view: only a tab that sends images looks, and it hands the trigger on.

    @Test func aViewThatSendsNoImagesLeavesThePasteAsItWas() {
        let view = RelayedTerminalView(frame: .zero)

        #expect(!withPasteboard([Self.file(Self.shot)]) { view.sendPastedImages(from: $0, for: .commandV) })
    }

    @Test func aViewThatSendsImagesHandsOnTheTriggerAndWhatItCameFrom() {
        let view = RelayedTerminalView(frame: .zero)
        var handed: [(ImagePasteTrigger, ImagePasteOrigin)] = []

        view.imagesPasted = { handed.append(($0, $1)) }

        #expect(withPasteboard([Self.file(Self.shot)]) { view.sendPastedImages(from: $0, for: .controlV) })
        #expect(withPasteboard([Self.picture(.png)]) { view.sendPastedImages(from: $0, for: .commandV) })
        #expect(!withPasteboard([Self.file(Self.notes)]) { view.sendPastedImages(from: $0, for: .commandV) })
        #expect(handed.map(\.0) == [.files([Self.shot]), .picture])
        #expect(handed.map(\.1) == [.controlV, .commandV])
    }

    // ⌃V is the key with V's key code, whatever the layout types there.

    private static func key(_ characters: String, code: UInt16, _ modifiers: NSEvent.ModifierFlags) -> NSEvent? {
        NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: 0, context: nil,
                         characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code)
    }

    @Test func controlVIsTakenByItsKeyCode() throws {
        #expect(TerminalKeyMonitor.isControlV(try #require(Self.key("\u{16}", code: 9, .control))))
        // A Cyrillic layout types м on that key.
        #expect(TerminalKeyMonitor.isControlV(try #require(Self.key("м", code: 9, .control))))
        // Dvorak's V is another key.
        #expect(!TerminalKeyMonitor.isControlV(try #require(Self.key("v", code: 47, .control))))
        #expect(!TerminalKeyMonitor.isControlV(try #require(Self.key("v", code: 9, [.control, .shift]))))
        #expect(!TerminalKeyMonitor.isControlV(try #require(Self.key("v", code: 9, .command))))
    }
}
