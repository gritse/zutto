//
//  AttachmentMakerTests.swift
//  ZuttoMobileTests
//

import CoreGraphics
import Foundation
import ImageIO
import Testing
import UIKit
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

    private func made(
        of data: Data,
        name: String = "Picture",
        isFile: Bool = false,
        limit: Int = MessageAttachment.byteLimit
    ) throws -> (attachment: MessageAttachment, bytes: Data, preview: Bool) {
        try read(AttachmentMaker.made(of: data, name: name, isFile: isFile, limit: limit, id: UUID(), in: files))
    }

    private func read(_ made: AttachmentMaker.Made) throws -> (attachment: MessageAttachment, bytes: Data, preview: Bool) {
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

    @Test(arguments: [true, false])
    func aHEICIsMadeAJPEGOfTheSameSize(isFile: Bool) throws {
        let made = try made(of: try picture(.heic, Self.place), name: "IMG_1.HEIC", isFile: isFile)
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
    @Test(arguments: [true, false])
    func aPictureThatLiesOnItsSideIsSentUpright(isFile: Bool) throws {
        let made = try made(of: try picture(.jpeg, [kCGImagePropertyOrientation: 6]), isFile: isFile)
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
            try AttachmentMaker.made(of: Data(count: MessageAttachment.byteLimit + 1), name: "large.bin", isFile: true, id: UUID(), in: files)
        }
    }

    // MARK: A picture that is added as a file

    /// It was sent as a JPEG of its first page.
    @Test func aScanOfSeveralPagesIsSentToTheByte() throws {
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, UTType.tiff.identifier as CFString, 3, nil))
        let page = try #require(CGImageSourceCreateWithData(try picture(.png) as CFData, nil))

        for _ in 0..<3 {
            CGImageDestinationAddImageFromSource(destination, page, 0, nil)
        }

        #expect(CGImageDestinationFinalize(destination))

        let made = try made(of: data as Data, name: "Scan.tiff", isFile: true)

        #expect(made.bytes == data as Data)
        #expect(made.attachment.name == "Scan.tiff")
        #expect(made.preview)
    }

    @Test func aPictureThatIsAFileKeepsItsNameAndEverythingInIt() throws {
        let data = try picture(.jpeg, Self.place)
        let made = try made(of: data, name: "Plan of the house.jpeg", isFile: true)

        #expect(made.bytes == data)
        #expect(made.attachment.name == "Plan of the house.jpeg")
        #expect(made.attachment.isPicture)
    }

    /// It is not made another one behind the person's back, and they are told of the way there is.
    @Test func aPictureThatIsAFileAndTooLargeIsRefusedAsOne() throws {
        let data = try noise(.png)

        #expect(throws: AttachmentMaker.Trouble.pictureTooLarge) {
            try AttachmentMaker.made(of: data, name: "screen.png", isFile: true, limit: data.count - 1, id: UUID(), in: files)
        }

        #expect(try made(of: data, name: "screen.png", isFile: true, limit: data.count).bytes == data)
    }

    // MARK: A photo that is too large

    /// A picture nobody can make small: each point is another colour.
    private func noise(_ type: UTType, width: Int = 600, height: Int = 400) throws -> Data {
        var random = SystemRandomNumberGenerator()
        var points = (0..<width * height).map { _ in UInt32.random(in: 0...UInt32.max, using: &random) }

        let context = try #require(CGContext(
            data: &points, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ))

        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil))

        CGImageDestinationAddImage(destination, try #require(context.makeImage()), [kCGImageDestinationLossyCompressionQuality: 1] as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))

        return data as Data
    }

    /// A lower quality first, in its full size, and only then smaller.
    @Test func aPhotoThatDoesNotFitIsMadeToFit() throws {
        let data = try noise(.png)

        #expect(try made(of: data, limit: data.count).bytes == data)

        let best = try made(of: data, limit: data.count - 1)
        let width = try #require(try properties(of: best.bytes)[kCGImagePropertyPixelWidth] as? Int)

        #expect(width == 600)
        #expect(best.attachment.name == "Picture.jpg")

        let lower = try made(of: data, limit: best.bytes.count - 1)

        #expect(try properties(of: lower.bytes)[kCGImagePropertyPixelWidth] as? Int == 600)
        #expect(lower.bytes.count < best.bytes.count)

        let smaller = try made(of: data, limit: 30_000)
        let size = try properties(of: smaller.bytes)

        #expect(smaller.bytes.count <= 30_000)
        #expect(try #require(size[kCGImagePropertyPixelWidth] as? Int) < 600)

        // It has its shape.
        let ratio = Double(try #require(size[kCGImagePropertyPixelWidth] as? Int)) / Double(try #require(size[kCGImagePropertyPixelHeight] as? Int))

        #expect(abs(ratio - 1.5) < 0.05)
    }

    // MARK: The camera

    /// The camera hands out what it saw and how to turn it.
    @Test func whatTheCameraTookIsSentUpright() throws {
        let source = try #require(CGImageSourceCreateWithData(try picture(.png) as CFData, nil))
        let seen = UIImage(cgImage: try #require(CGImageSourceCreateImageAtIndex(source, 0, nil)), scale: 1, orientation: .right)
        let made = try read(AttachmentMaker.made(of: seen, id: UUID(), in: files))
        let properties = try properties(of: made.bytes)

        #expect(made.attachment.name == "Photo.jpg")
        #expect(properties[kCGImagePropertyPixelWidth] as? Int == 40)
        #expect(properties[kCGImagePropertyPixelHeight] as? Int == 60)
        #expect((properties[kCGImagePropertyOrientation] as? Int ?? 1) == 1)
        #expect(made.preview)

        // Its left half is red, which is up once it was turned to the right.
        let image = try #require(CGImageSourceCreateWithData(made.bytes as CFData, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) })

        #expect(try color(of: image.cropping(to: CGRect(x: 5, y: 5, width: 30, height: 20)))[0] > 200)
        #expect(try color(of: image.cropping(to: CGRect(x: 5, y: 35, width: 30, height: 20)))[2] > 200)
    }

    /// What a picture of one colour has: red, green, blue.
    private func color(of image: CGImage?, in space: CGColorSpace = CGColorSpaceCreateDeviceRGB()) throws -> [UInt8] {
        var point = [UInt8](repeating: 0, count: 4)

        try point.withUnsafeMutableBytes { bytes in
            let reading = try #require(CGContext(
                data: bytes.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
            ))

            reading.draw(try #require(image), in: CGRect(x: 0, y: 0, width: 1, height: 1))
        }

        return point
    }

    /// The strongest red of an iPhone's camera is outside of what sRGB can say. Cut down to that it
    /// reads back as about 234, 51, 35.
    @Test func aCameraPhotoKeepsItsColours() throws {
        let wide = try #require(CGColorSpace(name: CGColorSpace.displayP3))
        let context = try #require(CGContext(
            data: nil, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 0,
            space: wide, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ))

        context.setFillColor(try #require(CGColor(colorSpace: wide, components: [1, 0, 0, 1])))
        context.fill(CGRect(x: 0, y: 0, width: 64, height: 64))

        let photo = UIImage(cgImage: try #require(context.makeImage()), scale: 1, orientation: .right)
        let made = try AttachmentMaker.made(of: photo, id: UUID(), in: files)

        defer { files.remove(made.attachment) }

        let source = try #require(CGImageSourceCreateWithURL(made.attachment.file as CFURL, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        let point = try color(of: image, in: wide)

        print("camera: \(point) in \(String(describing: image.colorSpace?.name))")
        #expect(point[0] > 245)
        #expect(point[1] < 20)
        #expect(point[2] < 20)
    }

    /// Colours nothing is drawn in with eight bits: it was refused as a file that cannot be read.
    @Test(arguments: [CGColorSpace.extendedLinearDisplayP3, CGColorSpace.itur_2100_HLG, CGColorSpace.genericGrayGamma2_2])
    func aCameraPhotoOfAnyColourSpaceIsSent(name: CFString) throws {
        let space = try #require(CGColorSpace(name: name))
        let isGray = space.model == .monochrome

        let context = try #require(CGContext(
            data: nil, width: 64, height: 48, bitsPerComponent: isGray ? 8 : 16, bytesPerRow: 0, space: space,
            bitmapInfo: isGray
                ? CGImageAlphaInfo.none.rawValue
                : CGImageAlphaInfo.noneSkipLast.rawValue | CGBitmapInfo.floatComponents.rawValue | CGBitmapInfo.byteOrder16Little.rawValue
        ))

        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 64, height: 48))

        let made = try read(AttachmentMaker.made(of: UIImage(cgImage: try #require(context.makeImage())), id: UUID(), in: files))

        #expect(try properties(of: made.bytes)[kCGImagePropertyPixelWidth] as? Int == 64)
        #expect(made.preview)
    }

    // MARK: Bringing it here

    /// Refused by its size, before any of it is read or copied.
    @Test func aLargeFileThatIsNoPictureIsNotBroughtHere() async throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)

        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        defer { try? FileManager.default.removeItem(at: folder) }

        let large = folder.appending(path: "disk.img")
        let small = folder.appending(path: "notes.txt")

        // Of a size alone: it takes no room.
        FileManager.default.createFile(atPath: large.path, contents: nil)
        try FileHandle(forWritingTo: large).truncate(atOffset: UInt64(MessageAttachment.byteLimit) + 1)
        try Data("text".utf8).write(to: small)

        await #expect(throws: AttachmentMaker.Trouble.tooLarge) {
            try await AttachmentMaker.load(.file(large))
        }

        guard case .file(let copy, let name) = try await AttachmentMaker.load(.file(small)) else {
            Issue.record("it was not brought here as a file")

            return
        }

        #expect(name == "notes.txt")
        #expect(try Data(contentsOf: copy) == Data("text".utf8))

        AttachmentMaker.discard(.file(copy, name: name))
        #expect(!FileManager.default.fileExists(atPath: copy.path))
    }
}
