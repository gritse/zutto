//
//  PictureOrientationTests.swift
//  ZuttoTerminalTests
//

#if os(iOS)

import Foundation
import Testing
import UIKit
@testable import ZuttoClient
@testable import ZuttoEngine
@testable import ZuttoProtocol
@testable import ZuttoTerminal

/// A program's picture is drawn the right way up: the terminal library drew each one upside
/// down on iOS, which no picture of one color shows. So this one has four corners, each of
/// a color of its own, and what the real view draws of them is looked at.
@MainActor
@Suite(.serialized)
struct PictureOrientationTests {
    /// How a picture reaches the view.
    enum Way: CaseIterable {
        /// As Claude Code sends one while it is watched: a file, for cells of the text.
        case live

        /// As the session sends one again to a view that was attached: its pixels, for the same cells.
        case painted

        /// At the cursor, as other programs do.
        case atTheCursor
    }

    private static let side = 40

    private let played = PlayedShell()

    @Test(arguments: Way.allCases)
    func aPictureIsDrawnTheRightWayUp(_ way: Way) async throws {
        // The library draws what came in the frames of a window.
        let window = UIWindow(frame: played.controller.view.frame)

        window.rootViewController = played.controller
        window.isHidden = false

        defer {
            window.isHidden = true
            window.rootViewController = nil
        }

        switch way {
        case .live:
            try await played.painted()
            show(Self.sending("a=T,U=1,q=2,f=100,i=5,p=1,c=8,r=4", try Self.file()) + Self.cells)

        case .painted:
            try await played.painted(
                Self.sending("a=t,q=2,i=5,f=32,s=\(Self.side),v=\(Self.side)", Data(Self.pixels))
                    + "\u{1B}_Ga=p,U=1,q=2,i=5,p=1,c=8,r=4\u{1B}\\" + Self.cells
            )

        case .atTheCursor:
            try await played.painted()
            show("\u{1B}[2;1H" + Self.sending("a=T,q=2,f=100,i=5,c=8,r=4,C=1", try Self.file()))
        }

        let view = try #require(played.view)
        var corners: Corners?

        #expect(await played.eventually {
            corners = Corners(of: view)

            return corners != nil
        })

        let seen = try #require(corners)

        #expect(seen.red.y < seen.blue.y && seen.green.y < seen.yellow.y, "upside down: \(seen)")
        #expect(seen.red.x < seen.green.x && seen.blue.x < seen.yellow.x, "mirrored: \(seen)")
    }

    private func show(_ text: String) {
        let bytes = Array(text.utf8)

        played.client.emit(.shellPrinted(bytes, read: bytes.count))
    }

    // MARK: - The picture

    /// Red and green above, blue and yellow below, from the top left.
    private static let pixels: [UInt8] = (0..<side).flatMap { row in
        (0..<side).flatMap { column -> [UInt8] in
            switch (row < side / 2, column < side / 2) {
            case (true, true): [255, 0, 0, 255]
            case (true, false): [0, 255, 0, 255]
            case (false, true): [0, 0, 255, 255]
            case (false, false): [255, 255, 0, 255]
            }
        }
    }

    private static func file() throws -> Data {
        let provider = try #require(CGDataProvider(data: Data(pixels) as CFData))

        let image = try #require(CGImage(
            width: side,
            height: side,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: side * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        ))

        return try #require(UIImage(cgImage: image).pngData())
    }

    /// One command, in as many pieces as its data takes.
    private static func sending(_ control: String, _ data: Data) -> String {
        var control = control + ","
        var rest = data.base64EncodedString()[...]
        var commands = ""

        repeat {
            let piece = rest.prefix(4096)

            rest = rest.dropFirst(4096)
            commands += "\u{1B}_G\(control)m=\(rest.isEmpty ? 0 : 1);\(piece)\u{1B}\\"
            control = ""
        } while !rest.isEmpty

        return commands
    }

    /// The cells that show the picture, eight by four from the second row on, each row of which says its number.
    private static let cells = ["\u{0305}", "\u{030D}", "\u{030E}", "\u{0310}"].enumerated().map { row, mark in
        "\u{1B}[\(row + 2);1H\u{1B}[38;2;0;0;5m\u{10EEEE}\(mark)\u{0305}" + String(repeating: "\u{10EEEE}", count: 7) + "\u{1B}[0m"
    }.joined()
}

/// Where the middle of each corner's color is in what a view draws, from its top left; `nil` until all four are there.
@MainActor
private struct Corners {
    let red: CGPoint
    let green: CGPoint
    let blue: CGPoint
    let yellow: CGPoint

    init?(of view: UIView) {
        let width = Int(view.bounds.width)
        let height = Int(view.bounds.height)
        let format = UIGraphicsImageRendererFormat()

        format.scale = 1
        view.layer.displayIfNeeded()

        let drawn = UIGraphicsImageRenderer(bounds: view.bounds, format: format).image { view.layer.render(in: $0.cgContext) }
        var bytes = [UInt8](repeating: 0, count: width * height * 4)

        guard let image = drawn.cgImage, let context = CGContext(
            data: &bytes,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }

        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))

        func middle(_ red: Bool, _ green: Bool, _ blue: Bool) -> CGPoint? {
            var sum = CGPoint.zero
            var count: CGFloat = 0

            for y in 0..<height {
                for x in 0..<width {
                    let start = (y * width + x) * 4

                    if (bytes[start] > 200) == red, (bytes[start + 1] > 200) == green, (bytes[start + 2] > 200) == blue {
                        sum.x += CGFloat(x)
                        sum.y += CGFloat(y)
                        count += 1
                    }
                }
            }

            // Fewer are the edge of something else.
            return count > 100 ? CGPoint(x: sum.x / count, y: sum.y / count) : nil
        }

        guard let red = middle(true, false, false), let green = middle(false, true, false),
              let blue = middle(false, false, true), let yellow = middle(true, true, false) else {
            return nil
        }

        self.red = red
        self.green = green
        self.blue = blue
        self.yellow = yellow
    }
}

#endif
