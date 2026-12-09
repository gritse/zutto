//
//  NSBitmapImageRepSample.swift
//  HangarTests
//

import AppKit

/// A picture of two by two pixels, as the pasteboard brings one.
enum NSBitmapImageRepSample {
    private static var image: NSBitmapImageRep? {
        NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 2, pixelsHigh: 2, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
    }

    static var png: Data? {
        image?.representation(using: .png, properties: [:])
    }

    static var tiff: Data? {
        image?.tiffRepresentation
    }
}
