//
//  AttachmentMaker.swift
//  Zutto
//

import ImageIO
import PhotosUI
import SwiftUI
import Synchronization
import UIKit
import UniformTypeIdentifiers
import ZuttoEngine

/// Makes of what the person chose what is sent, as a file of the app's own, in two steps: it
/// is brought here (`load`), which can take long, as from iCloud, and then made what is sent
/// (`make`), which takes much memory for a large photo, so one at a time.
///
/// **A photo** keeps its size and, wherever it can, its very bytes: what is sent is for the
/// program on the machine to scale. It is made a JPEG only when it is of a kind that programs
/// do not take from a path, as a HEIC, when it lies on its side and only says how to turn it,
/// which not every program heeds, and when it is too large otherwise. A JPEG that is too large
/// is made in a lower quality, and then smaller. Where it was taken is left out.
///
/// **A file** is sent as it is, a picture too: whoever adds one as a file means that file. Only
/// a HEIC and a picture that lies on its side are made what a photo is made.
nonisolated enum AttachmentMaker {
    struct Made: Sendable {
        let attachment: MessageAttachment
        let preview: UIImage?
    }

    /// What was brought here: a copy in the app's temporary folder, or what the camera took.
    enum Loaded: Sendable {
        case photo(URL)
        case file(URL, name: String)
        case image(UIImage)
    }

    enum Trouble: Error {
        case unreadable
        case tooLarge

        /// A picture that was added as a file, and would fit as a photo.
        case pictureTooLarge
    }

    /// The longer side of a small picture, in pixels.
    private static let previewSize = 400

    /// The kinds of picture that programs take from a path.
    private static let kept: [UTType] = [.png, .jpeg, .gif, .webP]

    /// The kinds an iPhone's camera writes, which they do not.
    private static let camera: [UTType] = [.heic, .heif]

    // MARK: Bringing it here

    /// Brings what was chosen here. Cancelled, it stops what the system still loads for it.
    @concurrent
    static func load(_ source: AttachmentSource) async throws -> Loaded {
        switch source {
        case .library(let item): .photo(try await copy(of: item))
        case .camera(let image): .image(image)
        case .file(let url): .file(try await copy(of: url), name: url.lastPathComponent)
        }
    }

    /// Removes a copy that nothing is made of.
    static func discard(_ loaded: Loaded) {
        switch loaded {
        case .photo(let copy), .file(let copy, _): try? FileManager.default.removeItem(at: copy)
        case .image: break
        }
    }

    /// Removes the copies an earlier run left. For the app's start.
    static func removeLeftovers() {
        _ = folder
    }

    /// Removes every copy there is, once nobody has a message it could be for.
    static func removeCopies() {
        for copy in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] {
            try? FileManager.default.removeItem(at: copy)
        }
    }

    /// Where the copies are until something was made of them. What an earlier run left there goes
    /// the first time it is asked for.
    private static let folder: URL = {
        let folder = FileManager.default.temporaryDirectory.appending(path: "Attachments", directoryHint: .isDirectory)

        try? FileManager.default.removeItem(at: folder)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.protectionKey: protection])

        return folder
    }()

    /// Locked with the phone, but for one that something is being made of (`withBytes`).
    private static let protection = FileProtectionType.completeUnlessOpen

    private static func copied(_ file: URL) throws -> URL {
        let copy = folder.appending(path: UUID().uuidString)

        try FileManager.default.copyItem(at: file, to: copy)
        try FileManager.default.setAttributes([.protectionKey: protection], ofItemAtPath: copy.path)

        return copy
    }

    /// A photo as the system hands it out, never the whole of it in memory.
    private struct PhotoFile: Transferable {
        let copy: URL

        static var transferRepresentation: some TransferRepresentation {
            FileRepresentation(importedContentType: .image) { received in
                PhotoFile(copy: try AttachmentMaker.copied(received.file))
            }
        }
    }

    private static func copy(of item: PhotosPickerItem) async throws -> URL {
        let loading = Mutex<Progress?>(nil)

        let photo = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { waiting in
                let progress = item.loadTransferable(type: PhotoFile.self) { waiting.resume(with: $0) }

                loading.withLock { $0 = progress }

                if Task.isCancelled {
                    progress.cancel()
                }
            }
        } onCancel: {
            loading.withLock { $0?.cancel() }
        }

        guard let photo else {
            throw Trouble.unreadable
        }

        return photo.copy
    }

    /// A file of another app's or of iCloud's. The system blocks the thread that waits for it, so
    /// that is none of those Swift's tasks run on.
    private static func copy(of url: URL) async throws -> URL {
        // It may be cancelled from any thread.
        nonisolated(unsafe) let coordinator = NSFileCoordinator()
        let isCancelled = Mutex(false)

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { waiting in
                DispatchQueue.global(qos: .userInitiated).async {
                    waiting.resume(with: Result {
                        // The coordinator can only be cancelled once it was asked.
                        guard !isCancelled.withLock({ $0 }) else {
                            throw CancellationError()
                        }

                        return try copy(of: url, by: coordinator)
                    })
                }
            }
        } onCancel: {
            isCancelled.withLock { $0 = true }
            coordinator.cancel()
        }
    }

    private static func copy(of url: URL, by coordinator: NSFileCoordinator) throws -> URL {
        let isScoped = url.startAccessingSecurityScopedResource()

        defer {
            if isScoped {
                url.stopAccessingSecurityScopedResource()
            }
        }

        var copy: URL?
        var trouble: Trouble?

        coordinator.coordinate(readingItemAt: url, options: .withoutChanges, error: nil) { url in
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0

            // A picture may be made smaller. Nothing else is even copied when it is too large, nor
            // is what is far too large.
            guard size <= MessageAttachment.byteLimit || (isPicture(url) && size <= MessageAttachment.byteLimit * 8) else {
                trouble = .tooLarge

                return
            }

            copy = try? copied(url)
        }

        guard let copy else {
            throw trouble ?? .unreadable
        }

        return copy
    }

    /// Whether a file is a picture, by its first bytes.
    private static func isPicture(_ url: URL) -> Bool {
        CGImageSourceCreateWithURL(url as CFURL, nil).flatMap(kind) != nil
    }

    /// The kind of picture something is; `nil` for what is none.
    private static func kind(of source: CGImageSource) -> UTType? {
        guard let type = CGImageSourceGetType(source).flatMap({ UTType($0 as String) }), type.conforms(to: .image), CGImageSourceGetCount(source) > 0 else {
            return nil
        }

        return type
    }

    // MARK: Making what is sent

    /// - Parameter files: Where it is written.
    @concurrent
    static func make(_ loaded: Loaded, id: UUID, in files: MessageFiles) async throws -> Made {
        defer {
            discard(loaded)
        }

        switch loaded {
        case .photo(let copy):
            return try withBytes(of: copy) { try made(of: $0, name: "Picture", id: id, in: files) }

        case .file(let copy, let name):
            return try withBytes(of: copy) { try made(of: $0, name: name, isFile: true, id: id, in: files) }

        case .image(let image):
            return try made(of: image, id: id, in: files)
        }
    }

    /// Hands out the bytes of a copy without the whole of it in memory. It is open meanwhile, so
    /// that it can be read to its end when the phone is locked: what is read from a file that is
    /// locked away by then ends the app.
    private static func withBytes(of copy: URL, _ make: (Data) throws -> Made) throws -> Made {
        guard let open = try? FileHandle(forReadingFrom: copy), let bytes = try? Data(contentsOf: copy, options: .mappedIfSafe) else {
            throw Trouble.unreadable
        }

        defer {
            try? open.close()
        }

        return try make(bytes)
    }

    /// - Parameters:
    ///   - isFile: Whether the person added it as a file, and not as a photo.
    ///   - limit: How many bytes it may have.
    static func made(
        of data: Data,
        name: String,
        isFile: Bool = false,
        limit: Int = MessageAttachment.byteLimit,
        id: UUID,
        in files: MessageFiles
    ) throws -> Made {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), let type = kind(of: source) else {
            guard data.count <= limit else {
                throw Trouble.tooLarge
            }

            return Made(attachment: try files.keep(data, id: id, name: name), preview: nil)
        }

        let sent = try isFile ? file(data, of: type, from: source, limit: limit) : photo(data, of: type, from: source, limit: limit)
        let title = (name as NSString).deletingPathExtension

        return Made(
            attachment: try files.keep(sent.bytes, id: id, name: sent.suffix.map { "\(title.isEmpty ? "Picture" : title).\($0)" } ?? name),
            preview: image(from: source, longest: previewSize).map { UIImage(cgImage: $0) }
        )
    }

    /// What the camera took, upright. It is encoded once, and away from the main thread.
    static func made(of image: UIImage, limit: Int = MessageAttachment.byteLimit, id: UUID, in files: MessageFiles) throws -> Made {
        let longest = Int(max(image.size.width, image.size.height) * image.scale)

        guard longest > 0, let bytes = jpeg(longest: longest, limit: limit, { drawn(image, longest: $0) }) else {
            throw Trouble.unreadable
        }

        return Made(
            attachment: try files.keep(bytes, id: id, name: "Photo.jpg"),
            preview: drawn(image, longest: min(longest, previewSize)).map { UIImage(cgImage: $0) }
        )
    }

    /// A small picture of one that was made before; `nil` for a file that is none.
    @concurrent
    static func preview(of attachment: MessageAttachment) async -> UIImage? {
        guard let source = CGImageSourceCreateWithURL(attachment.file as CFURL, nil) else {
            return nil
        }

        return image(from: source, longest: previewSize).map { UIImage(cgImage: $0) }
    }

    /// The bytes a picture is sent as, and the extension that says what they are; none for a
    /// file that keeps its name.
    private typealias Sent = (bytes: Data, suffix: String?)

    /// A picture that was added as a file: as it is, unless programs would not take it or would
    /// show it on its side. One of several pages is never made one of them.
    private static func file(_ data: Data, of type: UTType, from source: CGImageSource, limit: Int) throws -> Sent {
        let liesOnItsSide = kept.contains { type.conforms(to: $0) } && CGImageSourceGetCount(source) == 1 && !isUpright(source)

        guard camera.contains(where: { type.conforms(to: $0) }) || liesOnItsSide else {
            guard data.count <= limit else {
                throw Trouble.pictureTooLarge
            }

            return (data, nil)
        }

        return try jpeg(from: source, limit: limit)
    }

    private static func photo(_ data: Data, of type: UTType, from source: CGImageSource, limit: Int) throws -> Sent {
        guard let kind = kept.first(where: { type.conforms(to: $0) }), isUpright(source), data.count <= limit else {
            return try jpeg(from: source, limit: limit)
        }

        let suffix = kind.preferredFilenameExtension ?? "jpg"

        guard properties(of: source)[kCGImagePropertyGPSDictionary] != nil else {
            return (data, suffix)
        }

        if let placeless = withoutPlace(source, type: type), placeless.count <= limit {
            return (placeless, suffix)
        }

        return try jpeg(from: source, limit: limit)
    }

    private static func properties(of source: CGImageSource) -> [CFString: Any] {
        CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] ?? [:]
    }

    private static func isUpright(_ source: CGImageSource) -> Bool {
        (properties(of: source)[kCGImagePropertyOrientation] as? Int ?? 1) == 1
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

    // MARK: A JPEG that fits

    /// What is tried for a picture, in this order: its full size in a quality nobody tells from
    /// the picture, then in lower ones, and only then smaller. The last fits whatever it shows.
    private static let steps: [(size: Double, quality: Double)] = [
        (1, 0.92), (1, 0.8), (1, 0.65), (0.75, 0.8), (0.5, 0.8), (0.35, 0.8), (0.25, 0.65), (0.1, 0.5),
    ]

    private static func jpeg(from source: CGImageSource, limit: Int) throws -> Sent {
        let properties = properties(of: source)
        let longest = max(properties[kCGImagePropertyPixelWidth] as? Int ?? 0, properties[kCGImagePropertyPixelHeight] as? Int ?? 0)

        guard longest > 0, let bytes = jpeg(longest: longest, limit: limit, { image(from: source, longest: $0) }) else {
            throw Trouble.unreadable
        }

        return (bytes, "jpg")
    }

    /// The first of the steps that has no more bytes than the limit, as a JPEG that says nothing
    /// beside the picture.
    ///
    /// - Parameter picture: The picture upright, with its longer side this long.
    private static func jpeg(longest: Int, limit: Int, _ picture: (Int) -> CGImage?) -> Data? {
        var drawn: (longest: Int, image: CGImage)?

        for step in steps {
            let size = max(Int(Double(longest) * step.size), 1)

            // Each step gives back what it took before the next: a large photo takes much memory.
            let data = autoreleasepool { () -> Data? in
                if drawn?.longest != size {
                    drawn = nil
                    drawn = picture(size).map { (size, $0) }
                }

                return drawn.flatMap { jpeg(of: $0.image, quality: step.quality) }
            }

            guard let data else {
                return nil
            }

            if data.count <= limit {
                return data
            }
        }

        return nil
    }

    private static func jpeg(of image: CGImage, quality: Double) -> Data? {
        let data = NSMutableData()

        guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else {
            return nil
        }

        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)

        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }

    /// What the camera took, drawn upright in its own colours: an image renderer cuts the
    /// strongest of an iPhone's camera down to those of sRGB.
    private static func drawn(_ image: UIImage, longest: Int) -> CGImage? {
        let scale = CGFloat(longest) / max(image.size.width, image.size.height)
        let size = CGSize(width: max((image.size.width * scale).rounded(), 1), height: max((image.size.height * scale).rounded(), 1))

        // Nothing is drawn in some of them, as in those with more light than a JPEG has: then in the
        // colours of an iPhone's screen.
        let spaces = [image.cgImage?.colorSpace, CGColorSpace(name: CGColorSpace.displayP3)]
        var made: CGContext?

        for case let colors? in spaces where made == nil {
            made = CGContext(
                data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
                space: colors, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
            )
        }

        guard let context = made else {
            return nil
        }

        context.interpolationQuality = .high

        // As UIKit draws: from the top.
        context.translateBy(x: 0, y: size.height)
        context.scaleBy(x: 1, y: -1)

        UIGraphicsPushContext(context)

        defer {
            UIGraphicsPopContext()
        }

        image.draw(in: CGRect(origin: .zero, size: size))

        return context.makeImage()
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
