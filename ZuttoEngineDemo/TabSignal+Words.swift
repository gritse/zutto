//
//  TabSignal+Words.swift
//  ZuttoEngineDemo
//

import ZuttoEngine

extension TabSignal {
    /// What a dot says, in a word or two.
    var words: String {
        // `TabSignal` is a closed enum: every case is listed, so that a new one does not compile here.
        switch self {
        case .idle: "idle"
        case .finished: "finished"
        case .working: "working"
        case .failed: "failed"
        case .needsYou: "needs you"
        }
    }
}
