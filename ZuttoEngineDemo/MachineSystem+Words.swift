//
//  MachineSystem+Words.swift
//  ZuttoEngineDemo
//

import ZuttoEngine

extension MachineSystem {
    var words: String {
        switch self {
        case .linux: "Linux"
        case .mac: "Mac"
        }
    }
}
