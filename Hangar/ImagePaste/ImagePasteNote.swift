//
//  ImagePasteNote.swift
//  Hangar
//

import Foundation

/// What the window says over a tab's terminal about the images pasted into it.
nonisolated enum ImagePasteNote: Equatable, Sendable {
    /// They are on their way to the machine of this name.
    case sending(machine: String, count: Int)

    /// The machine of this name is not reached: nothing was sent.
    case notReached(machine: String)

    /// They were not kept on the machine of this name, for this reason, and nothing
    /// of them is left there.
    case failed(ImageStagingError, machine: String, count: Int)

    /// They were kept on the machine of this name, but the tab could not take their
    /// paths: it has no terminal any more.
    case notPasted(machine: String)

    var isSending: Bool {
        if case .sending = self { true } else { false }
    }

    var text: String {
        switch self {
        case .sending(let machine, let count):
            count == 1
                ? String(localized: "Sending the image to \(machine)…")
                : String(localized: "Sending \(count) images to \(machine)…")

        case .notReached(let machine):
            String(localized: "Nothing was sent: \(machine) is not reached.")

        case .failed(.tooLarge, _, _):
            String(localized: "Nothing was sent: an image is larger than 16 MiB.")

        case .failed(.tooMany, _, _):
            String(localized: "Nothing was sent: a paste takes at most \(PastedImage.countLimit) images, 64 MiB in all.")

        case .failed(.unreadable(let reason), _, let count):
            count == 1
                ? String(localized: "The image could not be read: \(reason)")
                : String(localized: "The images could not be read: \(reason)")

        case .failed(.notReached(let reason), let machine, _):
            String(localized: "Nothing was sent: \(machine) is not reached (\(reason)).")

        case .failed(.failed(let reason), let machine, let count):
            count == 1
                ? String(localized: "\(machine) did not keep the image: \(reason)")
                : String(localized: "\(machine) did not keep the images: \(reason)")

        case .notPasted(let machine):
            String(localized: "The image reached \(machine), but the tab has no terminal to paste its path into.")
        }
    }
}
