//
//  NSPasteboard+ImagePaste.swift
//  Hangar
//

import AppKit

extension NSPasteboard {
    /// What is on the pasteboard, as much as deciding whether a paste sends an image
    /// needs: the types of its items and the paths of its files. No picture is read.
    var imagePasteContents: PasteboardContents {
        let items = pasteboardItems ?? []

        return PasteboardContents(
            files: items.map(\.filePath),
            hasPicture: items.contains { $0.availableType(from: [.png, .tiff]) != nil },
            hasText: items.contains { $0.availableType(from: [.string]) != nil }
        )
    }

    /// The picture of the first item that has one, as the pasteboard has it: PNG, else
    /// TIFF. It is made PNG later, away from the main actor.
    var picture: PastedImage? {
        for item in pasteboardItems ?? [] {
            if let png = item.data(forType: .png) {
                return .png(png)
            }

            if let tiff = item.data(forType: .tiff) {
                return .tiff(tiff)
            }
        }

        return nil
    }
}
