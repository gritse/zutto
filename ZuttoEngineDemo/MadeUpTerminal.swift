//
//  MadeUpTerminal.swift
//  ZuttoEngineDemo
//

import ZuttoEngine

/// The made-up terminals this app shows, each named for what it is: a screen, and
/// each thing that can lie over a terminal, with and without a last picture.
enum MadeUpTerminal: String, CaseIterable, Identifiable {
    case shell, claudeCode
    case opening, openingSlowly
    case reconnecting, reconnectingNotReached, reconnectingNoPicture
    case shownElsewhere, shownElsewhereNoPicture
    case ended, endedNoPicture
    case failed
    case gone
    case connectionInDoubt
    case inputInDoubt
    case controlHeld

    var id: Self {
        self
    }

    /// The terminal, made anew.
    @MainActor
    func terminal() -> TabTerminal {
        switch self {
        case .shell: .preview(.shell)
        case .claudeCode: .preview(.claudeCode)
        case .opening: .preview(cover: .opening(isSlow: false))
        case .openingSlowly: .preview(cover: .opening(isSlow: true))
        case .reconnecting: .preview(cover: .reconnecting(nil))
        case .reconnectingNotReached: .preview(.shell, cover: .reconnecting(Trouble(.noAnswer)))
        case .reconnectingNoPicture: .preview(cover: .reconnecting(Trouble(.loginRefused)), hasPicture: false)
        case .shownElsewhere: .preview(cover: .shownElsewhere)
        case .shownElsewhereNoPicture: .preview(cover: .shownElsewhere, hasPicture: false)
        case .ended: .preview(.shell, cover: .ended(.shellEnded))
        case .endedNoPicture: .preview(.shell, cover: .ended(.lost), hasPicture: false)
        case .failed: .preview(cover: .failed(TerminalFailure(.tooManySessions)), hasPicture: false)
        case .gone: .preview(cover: .gone)
        case .connectionInDoubt: .preview(isConnectionInDoubt: true)
        case .inputInDoubt: .preview(doubtfulInput: .message("run the tests again and tell me what fails"))
        case .controlHeld: .preview(.shell, holdsControl: true)
        }
    }
}
