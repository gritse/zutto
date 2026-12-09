//
//  ImageStagingError.swift
//  Hangar
//

/// Why an image was not kept on the machine of the tab it was pasted into.
nonisolated enum ImageStagingError: Error, Equatable, Sendable {
    /// It is larger than `PastedImage.byteLimit`: nothing was sent.
    case tooLarge

    /// Its file on this Mac could not be read.
    case unreadable(reason: String)

    /// The machine was not reached.
    case notReached(reason: String)

    /// The machine did not keep it, or did not say where it is.
    case failed(reason: String)
}
