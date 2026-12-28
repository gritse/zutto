//
//  PictureSequences.swift
//  Zutto
//

import Foundation
import SwiftTerm

/// A picture the headless terminal has stored, and where it is placed, as the sequences
/// of the kitty graphics protocol that give another terminal the same.
///
/// Each says `q=2`, so that a terminal answers none of them, whether it takes it or
/// not: an answer would be typed into the shell.
nonisolated enum PictureSequences {
    /// How many bytes of base64 one sequence carries at most, as the protocol says.
    static let chunkSize = 4096

    /// Stores the picture under the ID it has, without showing it: its pixels as they
    /// are now, compressed when that makes them smaller. An animation is the frame it
    /// shows.
    ///
    /// - Returns: The sequences, in order, or `nil` when they are more than `limit`
    ///   bytes. A terminal has the picture with the last one, and until then it joins
    ///   every other graphics command to it.
    static func storing(_ image: KittyGraphicsRenderImage, within limit: Int = .max) -> [[UInt8]]? {
        // Base64 makes four bytes of three.
        let most = limit / 4 * 3
        let stream = PictureCompression.compressed(image.rgba, within: most)

        guard stream != nil || image.rgba.count <= most else {
            return nil
        }

        let text = Array(Data(stream ?? image.rgba).base64EncodedData())
        let compression = stream == nil ? "" : ",o=z"

        var control = "a=t,q=2,i=\(image.imageId),f=32,s=\(image.width),v=\(image.height),t=d\(compression)"
        var sequences: [[UInt8]] = []
        var rest = text[...]

        repeat {
            let chunk = rest.prefix(chunkSize)

            rest = rest.dropFirst(chunk.count)

            let start = Array("\u{1B}_G\(control),m=\(rest.isEmpty ? 0 : 1);".utf8)

            sequences.append(start + chunk + Array("\u{1B}\\".utf8))

            // Only the first one says what the picture is.
            control = "q=2"
        } while !rest.isEmpty

        return sequences.reduce(0) { $0 + $1.count } <= limit ? sequences : nil
    }

    /// Drops the picture that was begun and not finished, so that the next graphics
    /// command is taken for itself. It deletes the placements of its ID, of which there
    /// are none: the first sequence of `storing` took away what the ID had.
    static func givingUp(_ imageId: UInt32) -> [UInt8] {
        Array("\u{1B}_Ga=d,d=i,q=2,i=\(imageId)\u{1B}\\".utf8)
    }

    /// How many bytes `using` takes at most.
    static let longestUse = 48

    /// Has a terminal take a picture for the one that was used last, and nothing else: a
    /// terminal that is full lets go of the one that was not used for the longest time.
    ///
    /// It asks to place a part of the picture that begins where the picture ends. SwiftTerm
    /// looks the picture up, which is the use, and then refuses to place nothing
    /// (`KittyGraphics.swift`, `handleKittyPut` and `displayKittyImage`). Another terminal
    /// may place an empty picture instead, so it is for SwiftTerm alone. Taking the
    /// placements away and placing them again would do too, but a window that draws in
    /// between shows a gap, and a placement a program made meanwhile would be lost.
    static func using(_ image: KittyGraphicsRenderImage) -> [UInt8] {
        Array("\u{1B}_Ga=p,U=1,q=2,i=\(image.imageId),c=1,r=1,x=\(image.width)\u{1B}\\".utf8)
    }

    /// Places a stored picture for the placeholder cells that name it (`U=1`), which
    /// says how many cells it covers and not where: the cells are where it is.
    static func placingForPlaceholders(_ placement: KittyGraphicsRenderPlacement) -> [UInt8] {
        let source = placement.visibleSource
        let geometry = placement.geometry

        // 0 is a placement the program gave no ID.
        let id = placement.placementId == 0 ? "" : ",p=\(placement.placementId)"

        let control = "a=p,U=1,q=2,i=\(placement.imageId)\(id)"
            + ",c=\(geometry.columns),r=\(geometry.rows)"
            + ",x=\(source.x),y=\(source.y),w=\(source.width),h=\(source.height)"
            + ",X=\(placement.pixelOffsetX),Y=\(placement.pixelOffsetY),z=\(placement.zIndex)"

        return Array("\u{1B}_G\(control)\u{1B}\\".utf8)
    }
}
