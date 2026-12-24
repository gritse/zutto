//
//  ConnectionStage+Words.swift
//  ZuttoEngineDemo
//

import ZuttoEngine

extension ConnectionStage {
    /// What a stage is called here. `ConnectionStage` is a closed enum: every case is
    /// listed, so that a new one does not compile here.
    var words: String {
        switch self {
        case .reaching: "reaching the machine"
        case .hostKey: "the host key"
        case .login: "the login"
        case .agent: "the agent"
        }
    }
}
