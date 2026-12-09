//
//  ImagePasteTrigger.swift
//  Hangar
//

/// What a paste in a tab sends to the tab's machine as images, in place of pasting
/// (`decide`). Only a tab on another machine sends any: in one on this Mac a paste
/// is what it always was, and ⌃V is the program's.
nonisolated enum ImagePasteTrigger: Equatable, Sendable {
    /// Every item is an image file (`PastedImage.isImageFile`): each is sent, by
    /// these paths on this Mac.
    case files([String])

    /// The pasteboard's picture is sent, as PNG.
    case picture

    /// - ⌘V or ⌃V with files that are all images sends them. A file of another kind
    ///   among them pastes, on ⌘V, the paths on this Mac as before, and ⌃V goes to the
    ///   program.
    /// - ⌘V with a picture and no text, and ⌃V with a picture, text or not, sends the
    ///   picture. ⌘V with text pastes the text.
    /// - Anything else is `nil`: a paste as before, or ⌃V for the program.
    static func decide(_ key: ImagePasteKey, contents: PasteboardContents, onAnotherMachine: Bool) -> ImagePasteTrigger? {
        guard onAnotherMachine else {
            return nil
        }

        let paths = contents.files.compactMap(\.self)

        if !paths.isEmpty {
            guard paths.count == contents.files.count, paths.allSatisfy(PastedImage.isImageFile) else {
                return nil
            }

            return .files(paths)
        }

        guard contents.hasPicture, key == .controlV || !contents.hasText else {
            return nil
        }

        return .picture
    }

    /// How many images it sends.
    var count: Int {
        switch self {
        case .files(let paths): paths.count
        case .picture: 1
        }
    }
}
