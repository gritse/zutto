//
//  MachineDraft+Samples.swift
//  Zutto
//

import ZuttoEngine

extension MachineDraft {
    /// A Mac that can be added.
    static var sample: MachineDraft {
        var draft = MachineDraft.newMachine
        draft.host = "studio.local"
        draft.user = "anna"

        return draft
    }

    /// The same with a blank in its host, which no host has.
    static var sampleWithBadHost: MachineDraft {
        var draft = MachineDraft.sample
        draft.host = "my studio"

        return draft
    }
}
