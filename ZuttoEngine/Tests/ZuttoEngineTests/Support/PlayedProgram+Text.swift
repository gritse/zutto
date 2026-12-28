//
//  PlayedProgram+Text.swift
//  ZuttoEngineTests
//

import Foundation
@testable import ZuttoEngine

extension PlayedProgram {
    /// What it shows, without its colours, line by line.
    var lines: [String] {
        String(decoding: drawn(cols: 200, rows: 40), as: UTF8.self)
            .replacing(#/\x1B\[[0-9;?]*( q|[A-Za-z])/#, with: "")
            .components(separatedBy: "\r\n")
    }

    var text: String {
        lines.joined(separator: "\n")
    }
}
