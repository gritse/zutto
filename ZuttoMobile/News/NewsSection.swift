//
//  NewsSection.swift
//  Zutto
//

import Foundation
import ZuttoEngine

/// The tabs that want the same of the person: an answer, a look at what failed, or at what
/// is done; and those that want nothing, by what they do.
struct NewsSection: Identifiable {
    let signal: TabSignal
    let tabs: [WorkspaceTab]

    var id: TabSignal {
        signal
    }

    var title: LocalizedStringResource {
        switch signal {
        case .needsYou: "Needs You"
        case .failed: "Failed"
        case .finished: "Done"
        case .idle, .working: signal.words
        }
    }

    /// What waits for the person comes before what works by itself.
    private static let order: [TabSignal] = [.needsYou, .failed, .finished, .working, .idle]

    /// The sections there is something in, the most urgent first, each with its tabs in the
    /// order they came.
    static func sections(of tabs: [WorkspaceTab]) -> [NewsSection] {
        order.compactMap { signal in
            let tabs = tabs.filter { $0.signal == signal }

            return tabs.isEmpty ? nil : NewsSection(signal: signal, tabs: tabs)
        }
    }
}
