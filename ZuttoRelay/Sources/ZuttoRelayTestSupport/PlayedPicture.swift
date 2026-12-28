//
//  PlayedPicture.swift
//  ZuttoTests
//

import Foundation
import SwiftTerm
@testable import ZuttoRelay

/// Pictures as a program sends them with the kitty graphics protocol, and what a
/// terminal has of them, for tests that compare two terminals.
///
/// Escape sequences are written with `\u{1B}` for `ESC`.
nonisolated enum PlayedPicture {
    /// Bytes no compression makes smaller, the same for the same seed.
    static func noise(_ count: Int, seed: UInt32) -> [UInt8] {
        var number = seed

        return (0..<count).map { _ in
            number = number &* 1_664_525 &+ 1_013_904_223

            return UInt8(truncatingIfNeeded: number >> 24)
        }
    }

    /// The commands that store a picture under an ID, as a program sends them: one, or
    /// as many as its pixels take, of which only the last finishes it.
    static func storing(_ id: UInt32, width: Int, height: Int, pixels: [UInt8]) -> [String] {
        var control = "a=t,q=2,i=\(id),f=32,s=\(width),v=\(height)"
        var rest = Data(pixels).base64EncodedString()[...]
        var commands: [String] = []

        repeat {
            let chunk = rest.prefix(4096)

            rest = rest.dropFirst(4096)
            commands.append("\u{1B}_G\(control),m=\(rest.isEmpty ? 0 : 1);\(chunk)\u{1B}\\")
            control = "q=2"
        } while !rest.isEmpty

        return commands
    }

    /// A small picture of one value, 8 by 4 pixels, in one command.
    static func small(_ id: UInt32, value: UInt8 = 200) -> String {
        storing(id, width: 8, height: 4, pixels: [UInt8](repeating: value, count: 128)).joined()
    }

    /// A picture that takes many commands, and as many pieces to a window: 160 by 160
    /// pixels, 136 536 bytes in base64.
    static func large(_ id: UInt32, seed: UInt32 = 1) -> [String] {
        storing(id, width: 160, height: 160, pixels: noise(160 * 160 * 4, seed: seed))
    }

    /// A picture of one value, 800 by 600 pixels, and its placement: 1 920 000 bytes in
    /// a terminal, which keeps five of them on a screen, and few on the way.
    static func huge(_ id: UInt32) -> String {
        let image = KittyGraphicsRenderImage(
            imageId: id,
            imageNumber: nil,
            width: 800,
            height: 600,
            rgba: [UInt8](repeating: UInt8(id), count: 800 * 600 * 4),
            contentGeneration: 1
        )

        return String(decoding: (PictureSequences.storing(image) ?? []).joined(), as: UTF8.self) + placing(id)
    }

    /// Shows a stored picture in placeholder cells, 4 columns by 2 rows.
    static func placing(_ id: UInt32, more: String = "") -> String {
        "\u{1B}_Ga=p,U=1,q=2,i=\(id),c=4,r=2\(more)\u{1B}\\"
    }

    /// Two rows of placeholder cells in a color that names the picture, each cell with
    /// its row and its column.
    static func cells(color: String) -> String {
        "\u{1B}[\(color)m\u{10EEEE}\u{305}\u{305}\u{10EEEE}\u{305}\u{30D}\u{10EEEE}\u{305}\u{30E}\r\n"
            + "\u{10EEEE}\u{30D}\u{305}\u{10EEEE}\u{30D}\u{30D}\u{10EEEE}\u{30D}\u{30E}\u{1B}[0m\r\n"
    }
}

/// What a terminal has of one picture on the screen it shows.
nonisolated struct StoredPicture: Equatable {
    let pixels: [UInt8]

    /// Its placements for placeholder cells, in their order, each of those that say the
    /// same once: a cell shows the first that fits it.
    let placements: [String]
}

extension ViewlessTerminal {
    /// The pictures of the screen that is shown, by their IDs.
    var pictures: [UInt32: StoredPicture] {
        let snapshot = terminal.kittyGraphicsRenderSnapshot()

        return snapshot.imagesById.mapValues { image in
            var seen: Set<String> = []

            let placements = snapshot.placements
                .filter { $0.imageId == image.imageId && $0.isVirtual }
                .map {
                    "\($0.placementId) \($0.geometry.columns)x\($0.geometry.rows) \($0.visibleSource) \($0.pixelOffsetX) \($0.pixelOffsetY) \($0.zIndex)"
                }

            return StoredPicture(pixels: image.rgba, placements: placements.filter { seen.insert($0).inserted })
        }
    }

    /// Which part of which picture each placeholder cell shows, and where.
    var shownPictures: [String] {
        terminal
            .visibleKittyPlaceholderPlacements(snapshot: terminal.kittyGraphicsRenderSnapshot(), cellWidth: 8, cellHeight: 16)
            .map { "\($0.imageId) \($0.source) \($0.destination)" }
    }
}
