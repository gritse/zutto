//
//  ImageStagingError.swift
//  Hangar
//

/// Why the images of a paste were not kept on the machine of the tab they were
/// pasted into. Nothing of them is left there.
nonisolated enum ImageStagingError: Error, Equatable, Sendable {
    /// One is larger than `PastedImage.byteLimit`: nothing was sent.
    case tooLarge

    /// There are more than `PastedImage.countLimit` of them, or they are more than
    /// `PastedImage.totalByteLimit` together: nothing was sent.
    case tooMany

    /// A file on this Mac, or the pasteboard's picture, could not be read.
    case unreadable(reason: String)

    /// The machine was not reached.
    case notReached(reason: String)

    /// The machine did not keep one, or did not say where it is.
    case failed(reason: String)
}
