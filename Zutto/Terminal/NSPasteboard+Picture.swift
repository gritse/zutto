//
//  NSPasteboard+Picture.swift
//  Zutto
//

import AppKit

extension NSPasteboard {
    /// Puts a picture on the pasteboard in place of what is there, as PNG, which is how a
    /// screenshot copied to the clipboard comes: macOS makes the other kinds of it for an
    /// app that asks for one.
    ///
    /// - Returns: Whether it is there. The pasteboard is left as it was when the picture
    ///   cannot be made PNG.
    @discardableResult
    func setPicture(_ picture: CGImage) -> Bool {
        guard let png = NSBitmapImageRep(cgImage: picture).representation(using: .png, properties: [:]) else {
            return false
        }

        clearContents()

        return setData(png, forType: .png)
    }
}
