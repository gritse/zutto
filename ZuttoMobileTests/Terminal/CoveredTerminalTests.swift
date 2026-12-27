//
//  CoveredTerminalTests.swift
//  ZuttoMobileTests
//

import SwiftUI
import Testing
import UIKit
@testable import ZuttoEngine
@testable import ZuttoMobile
@testable import ZuttoTerminal

/// A tap on a terminal that something covers.
@MainActor
@Suite(.timeLimit(.minutes(1)), .serialized)
struct CoveredTerminalTests {
    private func page(of terminal: TabTerminal) throws -> HostedScreen {
        try HostedScreen(
            TerminalPage(terminal: terminal, style: .standard, pictures: TerminalPictures(), drafts: MessageDrafts(), isLeaving: false)
                .environment(ZuttoStore.preview())
        )
    }

    /// What the library does once it knows that a touch is a tap: it asks for the keyboard in
    /// the same turn.
    private func tap(_ view: PhoneTerminalView) -> Bool {
        _ = view.gestureRecognizerShouldBegin(UITapGestureRecognizer())

        return view.becomeFirstResponder()
    }

    /// Nothing can be typed there until the person did what the notice offers.
    @Test(arguments: [TerminalCover.shownElsewhere, .ended(.lost)])
    func aTapUnderANoticeThatWaitsForThePersonBringsNoKeyboard(_ cover: TerminalCover) async throws {
        let terminal = TabTerminal.preview(cover: cover)
        let screen = try page(of: terminal)

        defer { screen.close() }

        // It is painted once behind the notice.
        #expect(await eventually { screen.view(PhoneTerminalView.self) != nil && terminal.cover == cover && !(screen.view(PhoneTerminalView.self)?.tapBringsKeyboard() ?? true) })

        let view = try #require(screen.view(PhoneTerminalView.self))

        #expect(!tap(view))
        #expect(!terminal.isFocused)

        // Text is marked with the keyboard, by holding a word, also of a tab that ended.
        try await Task.sleep(for: .milliseconds(50))

        #expect(view.becomeFirstResponder())
    }

    @Test func aTapOnATerminalThatIsThereBringsTheKeyboard() async throws {
        let terminal = TabTerminal.preview()
        let screen = try page(of: terminal)

        defer { screen.close() }

        #expect(await eventually { screen.view(PhoneTerminalView.self) != nil && terminal.takesInput })
        #expect(tap(try #require(screen.view(PhoneTerminalView.self))))
        #expect(terminal.isFocused)
    }

    /// Whoever taps while a tab is being opened wants to type there in a moment.
    @Test func onlyWhatPassesByItselfLetsTheKeyboardCome() {
        let passing: [TerminalCover] = [.opening(isSlow: false), .opening(isSlow: true), .reconnecting(nil)]
        let waiting: [TerminalCover] = [.reconnecting(Trouble(.noAnswer)), .shownElsewhere, .ended(.lost), .gone, .failed(TerminalFailure(.noAnswer))]

        for cover in passing {
            #expect(cover.passesByItself, "\(cover)")
        }

        for cover in waiting {
            #expect(!cover.passesByItself, "\(cover)")
        }
    }
}
