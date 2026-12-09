//
//  NSPasteboard+ImagePaste.swift
//  Hangar
//

import AppKit

extension NSPasteboard {
    /// What is on the pasteboard, as much as deciding whether a paste sends an image
    /// needs. The picture itself is not read here: only `pngPicture` reads it.
    var imagePasteContents: PasteboardContents {
        let items = pasteboardItems ?? []

        return PasteboardContents(
            files: items.map(\.filePath),
            hasPicture: items.contains { $0.availableType(from: [.png, .tiff]) != nil },
            hasText: items.contains { $0.availableType(from: [.string]) != nil }
        )
    }

    /// The picture of the first item that has one, as PNG: as it is when it is PNG,
    /// made PNG from TIFF otherwise.
    var pngPicture: Data? {
        for item in pasteboardItems ?? [] {
            if let png = item.data(forType: .png) {
                return png
            }

            if let tiff = item.data(forType: .tiff), let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
                return png
            }
        }

        return nil
    }
}
