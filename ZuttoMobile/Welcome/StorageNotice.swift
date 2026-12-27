//
//  StorageNotice.swift
//  Zutto
//

import Foundation
import ZuttoEngine

/// What is said in place of the machines when their list cannot be read, and what can be
/// done about it.
struct StorageNotice: Equatable {
    enum Action: Equatable {
        /// Reads the list again.
        case tryAgain

        /// Sets the list aside and begins an empty one, once the person said so.
        case startOver
    }

    let text: LocalizedStringResource
    let action: Action

    /// `nil` for a list that was read, also for one that could not be saved: its machines
    /// are there.
    init?(_ storage: Storage) {
        switch storage {
        case .ready, .notSaved:
            return nil

        case .notReadableNow:
            text = "This iPhone does not hand out the list now. It is read again each time you open Zutto."
            action = .tryAgain

        case .unreadable(isFromANewerApp: true):
            text = "The list on this iPhone was written by a newer version of Zutto. Update this app to see it again."
            action = .startOver

        case .unreadable(isFromANewerApp: false):
            text = "The list on this iPhone cannot be read. What runs on your machines is not touched."
            action = .startOver
        }
    }
}
