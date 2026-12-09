//
//  TabTerminal+ImagePaste.swift
//  Hangar
//

import AppKit

extension TabTerminal {
    /// Sends the pasteboard's images to the tab's machine, in place of a paste, when
    /// the tab is on another machine and the key and the pasteboard say so
    /// (`ImagePasteTrigger`). Returns whether it did: when not, nothing happened, and
    /// the key does what it always did.
    func sendPastedImages(from pasteboard: NSPasteboard, for key: ImagePasteKey) -> Bool {
        // A tab on this Mac does not even look.
        guard let imagesPasted else {
            return false
        }

        switch ImagePasteTrigger.decide(key, contents: pasteboard.imagePasteContents, onAnotherMachine: true) {
        case .files(let paths):
            imagesPasted(paths.map { .file(path: $0) })

        case .picture:
            guard let png = pasteboard.pngPicture else {
                return false
            }

            imagesPasted([.data(png)])

        case nil:
            return false
        }

        return true
    }
}
