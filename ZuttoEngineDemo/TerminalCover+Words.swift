//
//  TerminalCover+Words.swift
//  ZuttoEngineDemo
//

import Foundation
import ZuttoEngine

extension TerminalCover? {
    /// What covers a terminal, in a few words. `TerminalCover` is a closed enum:
    /// every case is listed.
    var words: String {
        switch self {
        case nil: "none"
        case .opening(let isSlow): isSlow ? "opening, slowly" : "opening"
        case .reconnecting(nil): "reconnecting"
        case .reconnecting(let trouble?): "reconnecting: " + String(localized: trouble.explanation)
        case .shownElsewhere: "shown in another Zutto"
        case .ended(let ending): "ended: " + String(localized: ending.explanation)
        case .gone: "gone"
        case .failed(let failure): "failed: " + String(localized: failure.explanation)
        }
    }
}
