//
//  AttachmentMaker.swift
//  Zutto
//

import ImageIO
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers
import ZuttoEngine

/// Makes of what the person chose what is sent, as a file of the app's own.
///
/// A picture keeps its size and, wherever it can, its very bytes: what is sent is for the
/// program on the machine to scale. It is made a JPEG only when it is of a kind that programs
/// do not take from a path, as a HEIC, when it lies on its side and only says how to turn it,
/// which not every program heeds, and when it is too large otherwise. Where it was taken is
/// left out. Any other file is sent as it is.
nonisolated enum AttachmentMaker {
    struct Made: Sendable {
        let attachment: MessageAttachment
        let preview: UIImage?
    }

    enum Trouble: Error {
        case unreadable
        case tooLarge
    }

    /// The longer side of a small picture, in pixels.
    private static let previewSize = 400

    /// The kinds of picture that are sent as they are.
    private static let kept: [UTType] = [.png, .jpeg, .gif, .webP]

    /// Where the files are until they were sent. What an earlier run left there goes the
    /// first time one is made.
    private static let folder: URL = {
        let folder = FileManager.default.temporaryDirectory.appending(path: "Attachments", directoryHint: .isDirectory)

        try? FileManager.default.removeItem(at: folder)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])

        return folder
    }()

    @concurrent
    static func make(_ source: AttachmentSource, id: UUID) async throws -> Made {
        switch source {
        case .library(let item):
            guard let data = try await item.loadTransferable(type: Data.self) else {
                throw Trouble.unreadable
            }

            return try made(of: data, name: "Picture", id: id)

        case .camera(let data):
            return try made(of: data, name: "Photo", id: id)

        case .file(let url):
            return try made(of: read(url), name: url.lastPathComponent, id: id)
        }
    }

    /// A small picture of one that was made before; `nil` for a file that is none.
    @concurrent
    static func preview(of attachment: MessageAttachment) async -> UIImage? {
        guard let source = CGImageSourceCreateWithURL(attachment.file as CFURL, nil) else {
            return nil
        }

        return image(from: source, longest: previewSize).map { UIImage(cgImage: $0) }
    }

    static func remove(_ attachment: MessageAttachment) {
        try? FileManager.default.removeItem(at: attachment.file)
    }

    /// A file of another app's or of iCloud's, which is brought here first.
    private static func read(_ url: URL) throws -> Data {
        let isScoped = url.startAccessingSecurityScopedResource()

        defer {
            if isScoped {
                url.stopAccessingSecurityScopedResource()
            }
        }

        var data: Data?
        var trouble: Trouble?

        NSFileCoordinator().coordinate(readingItemAt: url, options: .withoutChanges, error: nil) { url in
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0

            // A picture may be smaller as a JPEG; what is far too large is not even read.
            guard size <= MessageAttachment.byteLimit * 8 else {
                trouble = .tooLarge

                return
            }

            data = try? Data(contentsOf: url)
        }

        guard let data else {
            throw trouble ?? .unreadable
        }

        return data
    }

    static func made(of data: Data, name: String, id: UUID) throws -> Made {
        guard
            let source = CGImageSourceCreateWithData(data as CFData, nil),
            let type = CGImageSourceGetType(source).flatMap({ UTType($0 as String) }),
            type.conforms(to: .image), CGImageSourceGetCount(source) > 0
        else {
            return Made(attachment: try written(data, name: name, id: id), preview: nil)
        }

        let (bytes, suffix) = try picture(data, of: type, from: source)
        let title = (name as NSString).deletingPathExtension

        return Made(
            attachment: try written(bytes, name: "\(title.isEmpty ? "Picture" : title).\(suffix)", id: id),
            preview: image(from: source, longest: previewSize).map { UIImage(cgImage: $0) }
        )
    }

    private static func written(_ data: Data, name: String, id: UUID) throws -> MessageAttachment {
        guard data.count <= MessageAttachment.byteLimit else {
            throw Trouble.tooLarge
        }

        let file = folder.appending(path: id.uuidString)

        try data.write(to: file)

        return MessageAttachment(id: id, file: file, name: name)
    }

    /// The bytes a picture is sent as, and the extension that says what they are.
    private static func picture(_ data: Data, of type: UTType, from source: CGImageSource) throws -> (Data, String) {
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] ?? [:]
        let isUpright = (properties[kCGImagePropertyOrientation] as? Int ?? 1) == 1

        if let kept = kept.first(where: { type.conforms(to: $0) }), isUpright, data.count <= MessageAttachment.byteLimit {
            let suffix = kept.preferredFilenameExtension ?? "jpg"

            guard properties[kCGImagePropertyGPSDictionary] != nil else {
                return (data, suffix)
            }

            if let placeless = withoutPlace(source, type: type) {
                return (placeless, suffix)
            }
        }

        guard let jpeg = jpeg(from: source, properties: properties) else {
            throw Trouble.unreadable
        }

        return (jpeg, "jpg")
    }

    /// The same picture, to the pixel, that does not say where it was taken.
    private static func withoutPlace(_ source: CGImageSource, type: UTType) -> Data? {
        let data = NSMutableData()

        guard let destination = CGImageDestinationCreateWithData(data, type.identifier as CFString, CGImageSourceGetCount(source), nil) else {
            return nil
        }

        let options = [kCGImageMetadataShouldExcludeGPS: true] as CFDictionary

        guard CGImageDestinationCopyImageSource(destination, source, options, nil) else {
            return nil
        }

        return data as Data
    }

    /// The picture upright and in its full size, as a JPEG that says nothing beside it.
    private static func jpeg(from source: CGImageSource, properties: [CFString: Any]) -> Data? {
        let longest = max(properties[kCGImagePropertyPixelWidth] as? Int ?? 0, properties[kCGImagePropertyPixelHeight] as? Int ?? 0)
        let data = NSMutableData()

        guard
            longest > 0,
            let image = image(from: source, longest: longest),
            let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)
        else {
            return nil
        }

        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.92] as CFDictionary)

        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }

    /// The picture upright, with its longer side at most this long.
    private static func image(from source: CGImageSource, longest: Int) -> CGImage? {
        CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: longest,
        ] as CFDictionary)
    }
}
