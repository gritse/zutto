//
//  NewsSection.swift
//  Zutto
//

import Foundation
import ZuttoEngine

/// The tabs that want the same of the person: an answer, a look at what failed, or at what
/// is done.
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

    /// The sections there is something in, the most urgent first, each with its tabs in the
    /// order they came.
    static func sections(of tabs: [WorkspaceTab]) -> [NewsSection] {
        TabSignal.allCases.filter(\.isNews).sorted(by: >).compactMap { signal in
            let tabs = tabs.filter { $0.signal == signal }

            return tabs.isEmpty ? nil : NewsSection(signal: signal, tabs: tabs)
        }
    }
}
