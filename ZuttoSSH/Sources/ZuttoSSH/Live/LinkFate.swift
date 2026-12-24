//
//  LinkFate.swift
//  Zutto
//

internal import Synchronization

/// What is known of a connection's end, for the connection and every program on it:
/// whether it was closed here, the first thing that went wrong, and, once it is over,
/// why.
final class LinkFate: Sendable {
    private struct Known {
        var isClosedHere = false
        var fault: String?
        var end: SSHLinkEnd?
    }

    private let known = Mutex(Known())

    /// Why it is over, once it is.
    var end: SSHLinkEnd? {
        known.withLock { $0.end }
    }

    var isClosedHere: Bool {
        known.withLock { $0.isClosedHere }
    }

    /// It is being closed here: whatever its end looks like, that is why.
    func closeHere() {
        known.withLock { $0.isClosedHere = true }
    }

    /// Something went wrong on it. The first is why it broke; what follows only
    /// follows from it.
    func failed(_ error: any Error) {
        let words = LinkWords.words(for: error)

        known.withLock { known in
            if known.fault == nil {
                known.fault = words
            }
        }
    }

    /// The connection is over.
    ///
    /// - Returns: Why, decided once.
    func finish() -> SSHLinkEnd {
        known.withLock { known in
            if let end = known.end {
                return end
            }

            let end: SSHLinkEnd

            if known.isClosedHere {
                end = .closedHere
            } else if let fault = known.fault {
                end = .broke(fault)
            } else {
                end = .machineClosed
            }

            known.end = end

            return end
        }
    }
}
