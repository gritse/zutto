//
//  CountsLine.swift
//  ZuttoEngineDemo
//

import SwiftUI
import ZuttoEngine

/// How many tabs there are in something, and how many show which signal, the most
/// urgent first, in one line.
struct CountsLine: View {
    let counts: TabCounts

    var body: some View {
        Text(words)
    }

    private var words: String {
        let signals = TabSignal.allCases.reversed()
            .filter { counts[$0] > 0 }
            .map { "\(counts[$0]) \($0.words)" }

        return (["\(counts.tabs) \(counts.tabs == 1 ? "tab" : "tabs")"] + signals).joined(separator: ", ")
    }
}
