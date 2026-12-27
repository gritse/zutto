//
//  KeyRowTests.swift
//  ZuttoMobileTests
//

import SwiftUI
import Testing
import UIKit
@testable import ZuttoEngine
@testable import ZuttoMobile
import ZuttoTerminal

/// How the row of keys looks on the screen, as its tab can be typed into and cannot any more.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct KeyRowTests {
    /// Where the row is, well below the screen's top, at which the system blurs what scrolls.
    private static let top: CGFloat = 300

    /// The parts of the row, 402 points wide.
    private static let write = CGRect(x: 8, y: top, width: 44, height: 56)
    private static let keys = CGRect(x: 70, y: top, width: 150, height: 56)
    private static let arrows = CGRect(x: 302, y: top, width: 44, height: 56)
    private static let hide = CGRect(x: 346, y: top, width: 44, height: 56)

    private struct Row: View {
        let terminal: TabTerminal

        var body: some View {
            KeyRow(terminal: terminal) {}
                .frame(width: 402)
                .padding(.top, KeyRowTests.top)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(.white)
                .ignoresSafeArea()
                .environment(\.colorScheme, .light)
        }
    }

    private func isBlack(_ part: CGRect, on screen: HostedScreen) throws -> Bool {
        try screen.darkestPoint(in: part) < 0.3
    }

    /// The keys of the capsule stayed black, while those beside it turned grey.
    @Test func everythingButWhatHidesTheKeyboardIsGreyOnceTheConnectionIsGone() async throws {
        let store = ZuttoStore.preview()
        let tab = try #require(store.machines.first?.workspaces?.first?.tabs.first)
        let terminal = store.terminal(for: tab.id)

        // Attached, as with a surface that shows it.
        let page = try HostedScreen(TerminalSurface(terminal))

        defer { page.close() }

        #expect(await eventually { terminal.takesInput })

        let screen = try HostedScreen(Row(terminal: terminal))

        defer { screen.close() }

        try await Task.sleep(for: .milliseconds(500))

        for part in [Self.write, Self.keys, Self.arrows, Self.hide] {
            #expect(try isBlack(part, on: screen), "\(part)")
        }

        store.director?.set(.troubled(Trouble(.noAnswer)), of: tab.id.machine)

        #expect(await eventually { terminal.cover != nil })

        try await Task.sleep(for: .seconds(1))

        for part in [Self.write, Self.keys, Self.arrows] {
            #expect(try !isBlack(part, on: screen), "\(part)")
        }

        #expect(try isBlack(Self.hide, on: screen))
    }

    /// Nothing covers the terminal then: that the keys are grey is all there is to see.
    @Test func keysAreGreyWhileTheConnectionProvesItself() async throws {
        let terminal = TabTerminal.preview(isConnectionInDoubt: true)
        let screen = try HostedScreen(Row(terminal: terminal))

        defer { screen.close() }

        try await Task.sleep(for: .milliseconds(500))

        #expect(terminal.cover == nil)

        for part in [Self.keys, Self.arrows] {
            #expect(try !isBlack(part, on: screen), "\(part)")
        }

        // A message can be begun, and the keyboard put away.
        for part in [Self.write, Self.hide] {
            #expect(try isBlack(part, on: screen), "\(part)")
        }
    }
}
