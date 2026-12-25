//
//  PlayedShell.swift
//  ZuttoTerminalTests
//

#if os(iOS)

import Foundation
import SwiftTerm
import Testing
import UIKit
@testable import ZuttoClient
@testable import ZuttoEngine
@testable import ZuttoProtocol
@testable import ZuttoTerminal

/// One attach's shell with the real view on a played session, and a surface for it
/// that is in no window: what the tests of the view start from.
@MainActor
final class PlayedShell {
    /// Whether the app counts as in front, which the shell asks before it makes a view.
    final class Presence {
        var isActive = true
    }

    let client = FakeTabClient()
    let session: TabSession
    let controller: SurfaceController
    let presence = Presence()
    let shell: any TabShelling

    static let tab = WorkspaceTab.ID(rawValue: "00000000-0000-4000-8000-000000000001/00000000-0000-4000-8000-0000000000A1")!

    init() {
        session = TabSession(attach: 1, client: client)
        controller = SurfaceController(terminal: ZuttoStore.live.terminal(for: Self.tab), style: .standard)
        controller.loadViewIfNeeded()
        controller.view.frame = CGRect(x: 0, y: 0, width: 390, height: 600)

        shell = PhoneTerminals(isAppActive: { [presence] in presence.isActive }).shell(for: session)
    }

    func eventually(within limit: Duration = .seconds(5), _ holds: () -> Bool) async -> Bool {
        let end = ContinuousClock.now + limit

        while !holds() {
            if ContinuousClock.now >= end {
                return false
            }

            try? await Task.sleep(for: .milliseconds(5))
        }

        return true
    }

    /// Longer than a size has to stand still before it is told.
    func settle() async {
        try? await Task.sleep(for: .milliseconds(400))
    }

    /// The sizes the session was told, in order, as "columns x rows".
    var told: [String] {
        sizes.map { "\($0.cols)x\($0.rows)" }
    }

    /// The sizes the session was told, in order.
    var sizes: [TerminalSize] {
        client.calls.compactMap { call in
            if case .resize(let size) = call {
                return size
            }

            return nil
        }
    }

    /// What was written to the session, each write by itself.
    var writes: [[UInt8]] {
        client.calls.compactMap { call in
            if case .write(let bytes) = call {
                return bytes
            }

            return nil
        }
    }

    /// The terminal's view in the surface.
    var view: PhoneTerminalView? {
        controller.view.subviews.compactMap { $0 as? PhoneTerminalView }.first
    }

    /// What the view's terminal has on its screen and above it, row by row, without
    /// what is blank at the end of a row and after the last row with anything on it.
    var screen: [String] {
        guard let view else {
            return []
        }

        // The library's view hands its terminal's text out as a selection.
        view.selectAll()

        let text = view.getSelection() ?? ""

        view.selectNone()

        var rows = text.split(separator: "\n", omittingEmptySubsequences: false).map { row in
            var row = String(row)

            while row.last == " " || row.last == "\0" {
                row.removeLast()
            }

            return row
        }

        while rows.last?.isEmpty == true {
            rows.removeLast()
        }

        return rows
    }

    /// The view's grid, as "columns x rows".
    var grid: String {
        guard let view else {
            return "none"
        }

        return "\(view.terminalDimensions.cols)x\(view.terminalDimensions.rows)"
    }

    /// What a program draws that has the whole screen and draws only when its size
    /// changes: every row of a grid, each with its number.
    static func wholeScreen(cols: Int, rows: Int) -> String {
        "\u{1B}[?1049h\u{1B}[2J" + (1...rows).map { "\u{1B}[\($0);1Hrow \($0) of \(rows) in \(cols)" }.joined()
    }

    /// The rows such a program drew, as the view has them.
    static func drawn(cols: Int, rows: Int) -> [String] {
        (1...rows).map { "row \($0) of \(rows) in \(cols)" }
    }

    /// Gives the surface a size, and lays it out.
    func setSize(_ width: CGFloat, _ height: CGFloat) {
        controller.view.frame = CGRect(x: 0, y: 0, width: width, height: height)
        controller.view.layoutIfNeeded()
    }

    /// Gives the surface a height, and lays it out.
    func setHeight(_ height: CGFloat) {
        controller.view.frame = CGRect(x: 0, y: 0, width: 390, height: height)
        controller.view.layoutIfNeeded()
    }

    /// The session paints the view that waits, in a grid, and the paint is awaited.
    func paint(_ bytes: String = "", cols: Int, rows: Int) async {
        var isPainted = false

        shell.onPainted = {
            isPainted = true
        }

        client.emit(.painted(RelayPaint(
            steps: [RelayPaintStep(cols: cols, rows: rows, bytes: Array(bytes.utf8))],
            programStatus: [],
            isShowingAlternateScreen: false
        )))

        #expect(await eventually { isPainted })
    }

    /// Attaches, has the session paint what a program left on the screen in the
    /// size it was told, and puts the view into the surface.
    func painted(_ bytes: String = "") async throws {
        shell.attach(for: controller.number)

        let size = try #require(sizes.first)

        await paint(bytes, cols: size.cols, rows: size.rows)

        shell.place(in: controller.number)
        session.takesInput = true
    }
}

#endif
