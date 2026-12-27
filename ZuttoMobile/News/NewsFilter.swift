//
//  NewsFilter.swift
//  Zutto
//

import Foundation
import ZuttoEngine

/// What the filtered list shows: what wants something of the person, always, and what the
/// person adds to it.
struct NewsFilter: Equatable {
    var isOn = false

    /// Also the tabs whose program works.
    var showsWorking = false

    /// Also those whose program waits and has nothing new to tell.
    var showsIdle = false

    /// The signals beside those that are news.
    var added: Set<TabSignal> {
        var added: Set<TabSignal> = []

        if showsWorking {
            added.insert(.working)
        }

        if showsIdle {
            added.insert(.idle)
        }

        return added
    }

    /// What the list is filtered by, in words.
    var words: String {
        let words: [LocalizedStringResource] = ["Needs Attention"]
            + (showsWorking ? [TabSignal.working.words] : [])
            + (showsIdle ? [TabSignal.idle.words] : [])

        return words.map { String(localized: $0) }.joined(separator: ", ")
    }

    @MainActor
    func sections(in store: ZuttoStore) -> [NewsSection] {
        NewsSection.sections(of: store.tabsWithNews + (added.isEmpty ? [] : store.tabs(showing: added)))
    }
}
