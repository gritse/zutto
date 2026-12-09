//
//  ImagePasteNote.swift
//  Hangar
//

import Foundation

/// What the window says over a tab's terminal about the images pasted into it.
nonisolated enum ImagePasteNote: Equatable, Sendable {
    /// They are on their way to the machine of this name.
    case sending(machine: String)

    /// The machine of this name is not reached: nothing was sent.
    case notReached(machine: String)

    /// They were not kept on the machine of this name, for this reason.
    case failed(ImageStagingError, machine: String)

    var isSending: Bool {
        if case .sending = self { true } else { false }
    }

    var text: String {
        switch self {
        case .sending(let machine):
            String(localized: "Sending the image to \(machine)…")

        case .notReached(let machine):
            String(localized: "The image was not sent: \(machine) is not reached.")

        case .failed(.tooLarge, _):
            String(localized: "The image was not sent: it is larger than 16 MB.")

        case .failed(.unreadable(let reason), _):
            String(localized: "The image could not be read: \(reason)")

        case .failed(.notReached(let reason), let machine):
            String(localized: "The image was not sent: \(machine) is not reached (\(reason)).")

        case .failed(.failed(let reason), let machine):
            String(localized: "\(machine) did not keep the image: \(reason)")
        }
    }
}
