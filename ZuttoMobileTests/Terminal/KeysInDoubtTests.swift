//
//  KeysInDoubtTests.swift
//  ZuttoMobileTests
//

import SwiftUI
import Testing
@testable import ZuttoEngine
@testable import ZuttoMobile
import ZuttoTerminal

/// When it is said that the last keys may be missing.
@MainActor
struct KeysInDoubtTests {
    @Test func itIsSaidOnceTheTerminalIsThereAgain() {
        #expect(TabTerminal.preview(doubtfulInput: .keys).saysKeysAreInDoubt)
        #expect(!TabTerminal.preview(cover: .reconnecting(nil), doubtfulInput: .keys).saysKeysAreInDoubt)
        #expect(!TabTerminal.preview().saysKeysAreInDoubt)
    }

    /// It is put back into its field, which says so itself.
    @Test func aMessageIsNotKeys() {
        #expect(!TabTerminal.preview(doubtfulInput: .message("run the tests")).saysKeysAreInDoubt)
    }

    @Test(.timeLimit(.minutes(1)))
    func itIsPutAwayByItself() async throws {
        let terminal = TabTerminal.preview(doubtfulInput: .keys)

        let screen = try HostedScreen(
            TerminalPage(terminal: terminal, style: .standard, pictures: TerminalPictures(), drafts: MessageDrafts(), isLeaving: false)
                .environment(ZuttoStore.preview())
        )

        defer { screen.close() }

        #expect(await eventually { terminal.doubtfulInput == nil })
    }
}
