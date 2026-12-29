//
//  FourCorners.swift
//  ZuttoTests
//

import Foundation

/// A picture whose corners all differ, so that one that is turned, or whose colors or
/// alpha changed, is told from it: red and green above, blue and a half transparent
/// yellow below.
enum FourCorners {
    static let width = 48
    static let height = 32

    /// The rows from the top, four bytes a pixel, the colors not multiplied by the alpha.
    static let rgba: [UInt8] = (0..<height).flatMap { row in
        (0..<width).flatMap { column -> [UInt8] in
            switch (row < height / 2, column < width / 2) {
            case (true, true): [255, 0, 0, 255]
            case (true, false): [0, 255, 0, 255]
            case (false, true): [0, 0, 255, 255]
            case (false, false): [255, 255, 0, 128]
            }
        }
    }

    /// What a program prints to show it at the top left in placeholder cells, 6 by 3, as
    /// Claude Code does.
    static var printed: String {
        let text = Array(Data(rgba).base64EncodedString())
        let chunks = stride(from: 0, to: text.count, by: 4096).map { String(text[$0..<min($0 + 4096, text.count)]) }
        let marks = ["\u{0305}", "\u{030D}", "\u{030E}", "\u{0310}", "\u{0312}", "\u{033D}"]

        var printed = ""

        for (index, chunk) in chunks.enumerated() {
            let more = index < chunks.count - 1 ? 1 : 0
            let control = index == 0 ? "a=T,U=1,q=2,f=32,s=\(width),v=\(height),i=7,p=1,c=6,r=3," : ""

            printed += "\u{1B}_G\(control)m=\(more);\(chunk)\u{1B}\\"
        }

        for row in 0..<3 {
            printed += "\u{1B}[\(row + 1);1H\u{1B}[38;2;0;0;7m"
            printed += (0..<6).map { "\u{10EEEE}" + marks[row] + marks[$0] }.joined()
        }

        return printed + "\u{1B}[0m"
    }
}
