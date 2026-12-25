//
//  PhoneConnections.swift
//  ZuttoEngine
//

internal import ZuttoClient
internal import ZuttoSSH

/// Owns the connection to each machine (`PhoneConnection`), one for each machine's
/// record, and knows whether the app is there. The store tells it three things: there
/// or away, a machine's record, and the person's go-ahead. What the connections did
/// comes back as actions.
///
/// Until the app is in front the first time, and while it is left, no connection
/// makes anything, whoever asks.
final class PhoneConnections {
    /// Receives what a connection did, as the action that tells the store.
    var onAction: (ConnectionsAction) -> Void = { _ in }

    let services: PhoneConnection.Services

    private var isThere = false

    /// The connections that are kept, by their numbers, and each machine's.
    private(set) var kept: [Int: PhoneConnection] = [:]
    private var numbers: [Machine.ID: Int] = [:]

    /// What the app let go of when it was left and is not done with yet, by the order
    /// it was let go in: the links that are not closed, and the tries that were under
    /// way and have not answered.
    var leaving: [Int: Leaving] = [:]
    var left = 0

    /// A link or a try the app's leaving waits for.
    struct Leaving {
        /// What waits for it, within `ConnectionTimes.leaving`.
        var waiting: Task<Void, Never>?

        /// Ends it at once, as the system says that the app's time is over.
        let endNow: () -> Void

        /// Whether it is a try that is still under way, which goes on as the return's
        /// own when the app comes back, and is waited for no more then. A link is
        /// closed all the same, and so is one that such a try made meanwhile.
        let isATryUnderWay: () -> Bool

        /// Waits for it, and ends it when `ConnectionTimes.leaving` is over.
        let wait: () async -> Void
    }

    init(services: PhoneConnection.Services) {
        self.services = services
    }

    /// A way of its own to a machine, for one who asks for its connection: one
    /// channel to the machine's agent, or one client of a tab. `nil` for a machine
    /// that has no connection.
    ///
    /// It is a new one at each call, and whoever is handed it never keeps it for the
    /// next channel or client: it remembers the link its owner rode, so one that were
    /// shared would let an old client's late doubt have a new link proven.
    func asker(for machine: Machine.ID) -> PhoneAsker? {
        numbers[machine].flatMap { kept[$0] }.map(PhoneAsker.init)
    }

    func execute(_ effect: ConnectionsEffect) {
        switch effect {
        case .keep(let request):
            keep(request)

        case .end(let number):
            end(number)

        case .goAhead(let number):
            kept[number]?.goAhead()

        case .open(let number):
            kept[number]?.open()

        case .askAgain(let number):
            kept[number]?.askAgain()

        case .holdBack(let number, let moment):
            kept[number]?.holdBack(until: moment)

        case .prove(let number):
            kept[number]?.prove()

        case .there:
            comeBack()

        case .away:
            goAway()

        case .closeLinks:
            closeLinks()

        case .closeLinksNow:
            closeLinksNow()
        }
    }

    /// Ends every connection, as the store goes. What they still report reaches
    /// nobody.
    func stop() {
        for number in kept.keys.sorted() {
            end(number)
        }

        closeLinksNow()
    }

    private func keep(_ request: ConnectionRequest) {
        let machine = request.machine
        let number = request.connection

        kept[number] = PhoneConnection(request, isThere: isThere, services: services) { [weak self, timing = services.timing] report in
            self?.onAction(.reported(machine, connection: number, report, at: timing.now))
        }

        numbers[machine] = number
    }

    private func end(_ number: Int) {
        guard let connection = kept.removeValue(forKey: number) else {
            return
        }

        if numbers[connection.request.machine] == number {
            numbers[connection.request.machine] = nil
        }

        connection.end()
    }

    /// The app is in front: every connection is told. A try that the leaving still
    /// waited for goes on as the return's own, and is waited for no more.
    private func comeBack() {
        isThere = true

        for connection in kept.values {
            connection.there()
        }

        letTriesBe()
    }

    /// The app was left: every connection is told, and hands over its link and the
    /// try it has under way.
    private func goAway() {
        isThere = false

        for number in kept.keys.sorted() {
            guard let connection = kept[number] else {
                continue
            }

            let handed = connection.away()

            if let link = handed.link {
                wait(for: link)
            }

            if let attempt = handed.attempt {
                wait(for: attempt, of: connection)
            }
        }
    }
}
