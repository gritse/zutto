//
//  ImagePasteTriggerTests.swift
//  HangarTests
//

import AppKit
import Testing
@testable import Hangar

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

    @Test(arguments: [ImagePasteKey.commandV, .controlV])
    func aTabOnThisMacSendsNothing(key: ImagePasteKey) {
        for contents in [Self.files(Self.shot), Self.pictureOnly, Self.pictureAndText, Self.textOnly] {
            #expect(ImagePasteTrigger.decide(key, contents: contents, onAnotherMachine: false) == nil)
        }
    }

    // Files.

    @Test(arguments: [ImagePasteKey.commandV, .controlV])
    func imageFilesAreSentWhicheverKey(key: ImagePasteKey) {
        #expect(ImagePasteTrigger.decide(key, contents: Self.files(Self.shot, Self.photo), onAnotherMachine: true) == .files([Self.shot, Self.photo]))
    }

    @Test(arguments: [ImagePasteKey.commandV, .controlV])
    func aFileOfAnotherKindAmongThemSendsNothing(key: ImagePasteKey) {
        #expect(ImagePasteTrigger.decide(key, contents: Self.files(Self.shot, Self.notes), onAnotherMachine: true) == nil)
        #expect(ImagePasteTrigger.decide(key, contents: Self.files(Self.notes), onAnotherMachine: true) == nil)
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

    @Test(arguments: [ImagePasteKey.commandV, .controlV])
    func textAloneSendsNothingAndControlVGoesToTheProgram(key: ImagePasteKey) {
        #expect(ImagePasteTrigger.decide(key, contents: Self.textOnly, onAnotherMachine: true) == nil)
        #expect(ImagePasteTrigger.decide(key, contents: PasteboardContents(), onAnotherMachine: true) == nil)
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
        let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 2, pixelsHigh: 2, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
        let item = NSPasteboardItem()

        if let data = type == .png ? image?.representation(using: .png, properties: [:]) : image?.tiffRepresentation {
            item.setData(data, forType: type)
        }

        return item
    }

    private static let pngSignature = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])

    @Test func aFileCopiedInFinderIsReadAsItsPathWithItsName() {
        let contents = withPasteboard([Self.file(Self.shot)]) { $0.imagePasteContents }

        #expect(contents == PasteboardContents(files: [Self.shot], hasPicture: false, hasText: true))
    }

    @Test func aScreenshotOnTheClipboardIsAPictureWithoutTextAndReadAsPNG() {
        let (contents, png) = withPasteboard([Self.picture(.png)]) { ($0.imagePasteContents, $0.pngPicture) }

        #expect(contents == PasteboardContents(files: [nil], hasPicture: true, hasText: false))
        #expect(png?.prefix(8) == Self.pngSignature)
    }

    @Test func aTIFFPictureIsMadePNG() {
        let png = withPasteboard([Self.picture(.tiff)]) { $0.pngPicture }

        #expect(png?.prefix(8) == Self.pngSignature)
    }

    @Test func textIsNoPicture() {
        let item = NSPasteboardItem()

        item.setString("hello", forType: .string)

        let (contents, png) = withPasteboard([item]) { ($0.imagePasteContents, $0.pngPicture) }

        #expect(contents == PasteboardContents(files: [nil], hasPicture: false, hasText: true))
        #expect(png == nil)
    }
}
