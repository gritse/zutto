//
//  Running+Words.swift
//  ZuttoEngineDemo
//

import ZuttoEngine

extension WorkspaceTab.Running {
    /// What runs in a tab, in a word or two.
    var words: String {
        // `Running` grows: what this app does not know is said as not known.
        switch self {
        case .nothing: "nothing"
        case .prompt: "a shell at its prompt"
        case .program(let name): name
        default: "not known"
        }
    }
}
