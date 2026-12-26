//
//  FailedChange+Words.swift
//  ZuttoEngineDemo
//

import ZuttoEngine

extension FailedChange.What {
    /// What the person did, in a word or two.
    var words: String {
        // `FailedChange.What` grows: what this app does not know is said as a change.
        switch self {
        case .newTab: "new tab"
        case .newWorkspace: "new workspace"
        case .rename: "rename"
        case .move: "move"
        case .close: "close"
        case .startAgain: "start again"
        case .start: "start"
        @unknown default: "change"
        }
    }
}

extension FailedChange.Why {
    /// Why it was not done, in a word or two.
    var words: String {
        // `FailedChange.Why` grows: what this app does not know is said as not known.
        switch self {
        case .notConnected: "not connected"
        case .refused(let said): "refused: " + said
        case .noAnswer: "no answer"
        case .gone: "gone"
        case .placeGone: "place gone"
        case .intoItself: "into itself"
        case .otherMachine: "other machine"
        @unknown default: "not known"
        }
    }
}
