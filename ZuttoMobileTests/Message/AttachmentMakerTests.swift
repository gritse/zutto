//
//  AttachmentMakerTests.swift
//  ZuttoMobileTests
//

import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import ZuttoEngine
@testable import ZuttoMobile

/// What is made of a picture or a file before it is sent.
struct AttachmentMakerTests {
    private let files = MessageFiles(folder: .temporaryDirectory.appending(path: "AttachmentMakerTests", directoryHint: .isDirectory))

    /// A picture of a kind, 60 by 40, whose left half is red and the rest blue.
    private func picture(_ type: UTType, _ properties: [CFString: Any] = [:]) throws -> Data {
        let context = try #require(CGContext(
            data: nil, width: 60, height: 40, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ))

        context.setFillColor(CGColor(red: 0, green: 0, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 60, height: 40))
        context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 30, height: 40))

        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil))

        CGImageDestinationAddImage(destination, try #require(context.makeImage()), properties as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))

        return data as Data
    }

    private static let place: [CFString: Any] = [
        kCGImagePropertyGPSDictionary: [
            kCGImagePropertyGPSLatitude: 50.06, kCGImagePropertyGPSLatitudeRef: "N",
            kCGImagePropertyGPSLongitude: 19.94, kCGImagePropertyGPSLongitudeRef: "E",
        ] as [CFString: Any],
    ]

    private func properties(of data: Data) throws -> [CFString: Any] {
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))

        return try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
    }

    private func made(of data: Data, name: String = "Picture") throws -> (attachment: MessageAttachment, bytes: Data, preview: Bool) {
        let made = try AttachmentMaker.made(of: data, name: name, id: UUID(), in: files)

        defer {
            files.remove(made.attachment)
        }

        return (made.attachment, try Data(contentsOf: made.attachment.file), made.preview != nil)
    }

    @Test(arguments: [(UTType.png, "png"), (.jpeg, "jpeg"), (.gif, "gif")])
    func aPictureThatProgramsTakeIsSentToTheByte(type: UTType, suffix: String) throws {
        let data = try picture(type)
        let made = try made(of: data)

        #expect(made.bytes == data)
        #expect(made.attachment.name == "Picture.\(suffix)")
        #expect(made.attachment.isPicture)
        #expect(made.preview)
    }

    @Test func aHEICIsMadeAJPEGOfTheSameSize() throws {
        let made = try made(of: try picture(.heic, Self.place), name: "IMG_1.HEIC")
        let properties = try properties(of: made.bytes)

        #expect(made.attachment.name == "IMG_1.jpg")
        #expect(made.bytes.starts(with: [0xFF, 0xD8]))
        #expect(properties[kCGImagePropertyPixelWidth] as? Int == 60)
        #expect(properties[kCGImagePropertyPixelHeight] as? Int == 40)
        #expect(properties[kCGImagePropertyGPSDictionary] == nil)
    }

    /// The place goes, and the picture is the one it was: nothing is drawn anew.
    @Test func whereAPictureWasTakenIsNotSent() throws {
        let data = try picture(.jpeg, Self.place)

        #expect(try properties(of: data)[kCGImagePropertyGPSDictionary] != nil)

        let made = try made(of: data)

        #expect(try properties(of: made.bytes)[kCGImagePropertyGPSDictionary] == nil)
        #expect(try pixels(of: made.bytes) == pixels(of: data))
    }

    private func pixels(of data: Data) throws -> Data {
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))

        return try #require(image.dataProvider?.data) as Data
    }

    /// A photo taken upright says only how to turn it, which not every program heeds.
    @Test func aPictureThatLiesOnItsSideIsSentUpright() throws {
        let made = try made(of: try picture(.jpeg, [kCGImagePropertyOrientation: 6]))
        let properties = try properties(of: made.bytes)

        #expect(properties[kCGImagePropertyPixelWidth] as? Int == 40)
        #expect(properties[kCGImagePropertyPixelHeight] as? Int == 60)
        #expect((properties[kCGImagePropertyOrientation] as? Int ?? 1) == 1)
    }

    @Test func anyOtherFileIsSentAsItIs() throws {
        let data = Data("%PDF-1.7 not really".utf8)
        let made = try made(of: data, name: "Report 2026.pdf")

        #expect(made.bytes == data)
        #expect(made.attachment.name == "Report 2026.pdf")
        #expect(!made.attachment.isPicture)
        #expect(!made.preview)
    }

    @Test func aFileOverTheLimitIsRefused() {
        #expect(throws: AttachmentMaker.Trouble.tooLarge) {
            try AttachmentMaker.made(of: Data(count: MessageAttachment.byteLimit + 1), name: "large.bin", id: UUID(), in: files)
        }
    }
}
