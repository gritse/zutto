//
//  CopiedPictureTests.swift
//  ZuttoTests
//

import AppKit
import SwiftTerm
import Testing
@testable import Zutto

/// What "Copy Image" puts on the pasteboard: one of the test's own, never the person's.
@MainActor
struct CopiedPictureTests {
    /// The pixels as they are in the file, the colors not multiplied by the alpha.
    private func pixels(_ image: NSBitmapImageRep) -> [UInt8] {
        (0..<image.pixelsHigh).flatMap { y in
            (0..<image.pixelsWide).flatMap { x -> [UInt8] in
                var pixel = [Int](repeating: 0, count: 4)

                image.getPixel(&pixel, atX: x, y: y)

                return pixel.map(UInt8.init(clamping:))
            }
        }
    }

    @Test func pictureIsCopiedAsAPNGOfItsOwnPixels() throws {
        let view = RelayedTerminalView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
        let pasteboard = NSPasteboard.withUniqueName()

        defer { pasteboard.releaseGlobally() }

        pasteboard.setString("before", forType: .string)
        view.feed(text: FourCorners.printed)

        let picture = try #require(view.kittyImage(at: CGPoint(x: 12, y: 588)))

        #expect(pasteboard.setPicture(picture))

        let png = try #require(pasteboard.data(forType: .png))
        let copied = try #require(NSBitmapImageRep(data: png))

        #expect(copied.pixelsWide == FourCorners.width)
        #expect(copied.pixelsHigh == FourCorners.height)
        #expect(copied.hasAlpha)
        #expect(!copied.bitmapFormat.contains(.alphaFirst))
        #expect(copied.bitmapFormat.contains(.alphaNonpremultiplied))
        #expect(pixels(copied) == FourCorners.rgba)
        #expect(pasteboard.string(forType: .string) == nil)

        // Zutto's own paste into a tab on another machine takes it, and so does an app
        // that asks for an image of any kind.
        #expect(pasteboard.imagePasteContents == PasteboardContents(files: [nil], hasPicture: true, hasText: false))
        #expect(pasteboard.picture == .png(png))
        #expect(pasteboard.canReadObject(forClasses: [NSImage.self]))
    }
}
