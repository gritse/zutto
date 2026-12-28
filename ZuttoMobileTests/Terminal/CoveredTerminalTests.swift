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

    /// Has the library answer a tap, as UIKit does once it is known to be no double tap: with
    /// its own recognizer, which has ended for that long.
    private func tap(_ view: PhoneTerminalView) throws {
        let recognizer = try #require(view.gestureRecognizers?.compactMap { $0 as? UITapGestureRecognizer }.first { $0.numberOfTapsRequired == 1 })
        let answers = [NSSelectorFromString("singleTap:"), NSSelectorFromString("wasTapped")]

        recognizer.setValue(UIGestureRecognizer.State.ended.rawValue, forKey: "state")

        for answer in answers {
            try #require(view.responds(to: answer))
            view.perform(answer, with: recognizer)
        }

        recognizer.setValue(UIGestureRecognizer.State.possible.rawValue, forKey: "state")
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

        try tap(view)

        #expect(!view.isFirstResponder)
        #expect(!terminal.isFocused)
        #expect(terminal.taps == 0)

        // Text is marked with the keyboard, by holding a word, also of a tab that ended.
        try await Task.sleep(for: .milliseconds(50))

        #expect(view.becomeFirstResponder())
    }

    @Test func aTapOnATerminalThatIsThereBringsTheKeyboard() async throws {
        let terminal = TabTerminal.preview()
        let screen = try page(of: terminal)

        defer { screen.close() }

        #expect(await eventually { screen.view(PhoneTerminalView.self) != nil && terminal.takesInput })

        try tap(try #require(screen.view(PhoneTerminalView.self)))

        #expect(terminal.isFocused)
        #expect(await eventually { terminal.taps == 1 })
    }

    /// As after a sheet, or as its tab is opened again: a field that is open stays.
    @Test func aKeyboardThatComesBackByItselfIsNoTap() async throws {
        let terminal = TabTerminal.preview()
        let screen = try page(of: terminal)

        defer { screen.close() }

        #expect(await eventually { screen.view(PhoneTerminalView.self) != nil && terminal.takesInput })

        terminal.isFocused = true

        #expect(await eventually { terminal.isFocused })

        try await Task.sleep(for: .milliseconds(100))

        #expect(terminal.taps == 0)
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
