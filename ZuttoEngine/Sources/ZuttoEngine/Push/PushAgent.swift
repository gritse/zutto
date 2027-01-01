//
//  PushAgent.swift
//  ZuttoEngine
//

internal import Foundation
internal import ZuttoProtocol
internal import ZuttoPush

/// Where the phone is with one machine's agent about its messages.
nonisolated struct PushAgent: Equatable, Sendable {
    /// What an agent is told about this phone: all that it can differ in. The keys go with
    /// the phone's id, and the public one is worked out only as it is sent.
    enum Word: Equatable, Sendable {
        case tell(phone: UUID, address: PushSecret, states: [String], rules: CatalogPushRules)

        /// Tell this phone nothing more under that id.
        case tellNoMore(phone: UUID)
    }

    /// What it answered to being told to tell.
    enum Answer: Equatable, Sendable {
        /// It does, and how the last message to this phone went, in its own word; `nil` when
        /// there was none.
        case takes(last: String?)

        /// It does not know the request.
        case isTooOld

        /// It does not, with its words.
        case refuses(said: String)
    }

    /// What it was told about this machine on the connection there is; `nil` until it was told
    /// something.
    var told: Word?

    /// The word whose answer is awaited, one at a time: that one, or one about another name of
    /// the same computer.
    var awaited: Word?

    /// Whether the name that the awaited word ends was told to tell since, over its own
    /// connection: nobody knows which of the two the agent takes last.
    var isOvertaken = false

    /// The phone's ids that it was told on this connection to tell nothing more.
    var ended: Set<UUID> = []

    /// The last answer, and what to: it stands also once the connection is gone.
    var answered: (word: Word, answer: Answer)?

    /// The message the person asked it for.
    var test: PushTest?

    /// Whether it took what it was told on this connection, and so tells this phone.
    var takesWhatItWasTold: Bool {
        guard told != nil, awaited != told, told == answered?.word, case .takes = answered?.answer else {
            return false
        }

        return true
    }

    /// Whether it can be asked for a message now: it is connected and tells this phone.
    var canTest: Bool {
        takesWhatItWasTold && test?.isRunning != true
    }

    /// It is told this, and its answer is awaited.
    mutating func say(_ word: Word) {
        awaited = word
        isOvertaken = false

        // One about another name of the computer changes nothing of what it was told about this.
        if word.isTelling || told?.phone == word.phone || told == nil {
            told = word
        }
    }

    static func == (one: PushAgent, other: PushAgent) -> Bool {
        one.told == other.told && one.awaited == other.awaited && one.isOvertaken == other.isOvertaken
            && one.ended == other.ended && one.test == other.test
            && one.answered?.word == other.answered?.word && one.answered?.answer == other.answered?.answer
    }

    /// The connection is gone: nothing that was sent on it is answered any more, and the next
    /// one begins anew.
    mutating func loseConnection() {
        told = nil
        awaited = nil
        isOvertaken = false
        ended = []

        if test?.stage == .asked {
            test = nil
        }
    }
}
