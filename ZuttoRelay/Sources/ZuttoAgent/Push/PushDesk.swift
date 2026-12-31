//
//  PushDesk.swift
//  Zutto Agent
//

import Foundation
import ZuttoPush
import ZuttoRelay

/// The phones that are told when a program on this machine needs the person: between the
/// keeper, which says what happened, and what sends a message. The keeper hands it facts and,
/// when a message is made, what it is about; everything else is here.
///
/// It owns the decider (`PushDecider`), how each phone is reached (`PushPhone`), the file of
/// both (`PushFile`), one wait until the decider wants to be asked again, and the sendings
/// that are on their way. There is one way in, `take(_:)`: the moment, the decider, the file
/// when what is kept changed, then what is to be done, then the wait.
///
/// ```
/// heard, ended, client ─► take ─► PushDecider ─► orders ─► a task for each: seal, PushCourier
///                           ▲                                              │
///                           └──────────────── answered ◄───────────────────┘
/// ```
///
/// A phone and a session have one sending at a time, with a token of its own. What a sending
/// says counts while its token is the current one, so that one that was withdrawn says
/// nothing of the one in its place; that it arrived counts as well, unless the one in its
/// place is about the same need, which then says it itself.
///
/// What a phone asks is in `PushDesk+Asking.swift`.
@MainActor
final class PushDesk {
    /// A sending on its way.
    private struct Sending {
        let need: PushNeed
        let token: Int
        let task: Task<Void, Never>
    }

    /// The longest it waits before it looks at the clock again, which may have been set.
    static let longestWait = 60_000

    /// How long the machine has to have slept, or been paused, for its waking to count.
    static let shortestSleep = Duration.seconds(5)

    /// How much later than it wants to be asked it may be. Without one, macOS makes a wait of
    /// a minute some seconds longer.
    static let waitTolerance = Duration.milliseconds(500)

    /// What a message about a session is about, as the keeper has it now, or `nil` for one it
    /// does not have.
    var subject: @MainActor (_ session: String) -> PushSubject? = { _ in nil }

    /// What hands a message to the server, once.
    var sending: any PushSending = NoPushSending()

    private(set) var decider: PushDecider
    private(set) var phones: [String: PushPhone]

    /// How the last message to each phone went.
    var last: [String: CatalogPushReport.Last] = [:]

    private let file: PushFile

    /// Why each phone was told something, or was not.
    let record: PushLog
    let clock: @Sendable () -> PushMoment?
    private let timeAsleep: @Sendable () -> Duration
    let log: SessionLog

    /// Whether the file is a later agent's, or could not be opened: it is left alone, and no
    /// phone is taken.
    let isFileLeftAlone: Bool

    /// Whether the file has not what is kept, as it could not be written.
    private var isFileBehind = false

    /// This run of the agent, in its marks: what an app heard of another one says nothing here.
    private let run = String(UInt64.random(in: .min ... .max), radix: 36)

    /// The numbers of the connections there are, in the order they were made.
    private var connections: [ObjectIdentifier: Int] = [:]
    private var connectionsSoFar = 0

    private var sendings: [PushDecider.Pair: Sending] = [:]
    private var tokens = 0
    private var waiting: Task<Void, Never>?

    /// How long the machine had slept in all when that was last taken into account.
    private var knownSleep: Duration
    private(set) var isClosed = false

    /// - Parameters:
    ///   - sessions: The sessions the catalog has.
    ///   - clock: The moment, or `nil` while it is not known.
    ///   - timeAsleep: How long the machine slept in all, since some moment.
    init(
        file: CatalogFile,
        sessions: Set<String>,
        clock: @escaping @Sendable () -> PushMoment? = PushMoment.now,
        timeAsleep: @escaping @Sendable () -> Duration = { [meter = SleepMeter()] in meter.read().asleep },
        log: SessionLog
    ) {
        self.file = PushFile(file: file)
        record = PushLog(file: file, log: log)
        self.clock = clock
        self.timeAsleep = timeAsleep
        knownSleep = timeAsleep()
        self.log = log

        var kept: [(PushPhone, PushWish)] = []

        switch self.file.read() {
        case .phones(let read):
            kept = read
            isFileLeftAlone = false

        case .later(let format):
            log.error("The phones in \(file.place.push) are a later agent's, of format \(format): none is told anything, and the file is left as it is")
            isFileLeftAlone = true

        case .closed(let error):
            log.error("The phones in \(file.place.push) cannot be opened: \(String(cString: strerror(error))). None is told anything, and the file is left as it is")
            isFileLeftAlone = true

        case .unreadable:
            log.error("The phones in \(file.place.push) cannot be read: none is told anything until it asks again")
            isFileLeftAlone = false
        }

        phones = Dictionary(uniqueKeysWithValues: kept.map { ($0.0.id, $0.0) })
        decider = PushDecider(phones: kept.map(\.1), sessions: sessions, at: clock() ?? PushMoment(wall: 0, steady: 0))

        for (_, wish) in kept {
            last[wish.phone] = wish.missingSince.map { CatalogPushReport.Last(at: $0, result: PushOutcome.unknownAddress.rawValue) }
        }
    }

    /// Ends the while after the start in which everything is held: for a test, which does not wait
    /// for half a minute.
    func endQuietStart() {
        decider.quietUntil = .min
    }

    /// Takes what happened, and does what follows from it.
    func take(_ happening: PushHappening) {
        noticeSleep()
        follow(happening)
    }

    // MARK: Marks

    /// An event that says what programs report, with how far a subscriber heard once it has it
    /// (`CatalogEvent.mark`): every report taken until now, as each one that is news is told in this
    /// event or was in one before.
    func marked(_ event: CatalogEvent) -> CatalogEvent {
        var event = event

        event.mark = "\(run)-\(decider.reports)"

        return event
    }

    /// The report an app heard up to by a mark, or `nil` for one that is not of this run.
    func report(of mark: String?) -> Int? {
        guard let mark, mark.hasPrefix(run + "-"), let report = Int(mark.dropFirst(run.count + 1)), (0...decider.reports).contains(report) else {
            return nil
        }

        return report
    }

    // MARK: Connections

    /// A connection was made. It has its number from now on, and not from the first word on it: a
    /// word that was under way while an app made its next connection arrives behind the first ones
    /// on that.
    func accepted(_ connection: AnyObject) {
        _ = number(of: connection)
    }

    /// The number of a connection: one that was made later has a higher one.
    func number(of connection: AnyObject) -> Int {
        let id = ObjectIdentifier(connection)

        if let number = connections[id] {
            return number
        }

        connectionsSoFar += 1
        connections[id] = connectionsSoFar

        return connectionsSoFar
    }

    /// A connection ended.
    func hungUp(_ connection: AnyObject) {
        guard let number = connections.removeValue(forKey: ObjectIdentifier(connection)) else {
            return
        }

        take(.hungUp(connection: number))
    }

    /// Takes that the machine slept, before anything else that happened since: what was held
    /// when the lid was closed would go out in the moment it is opened.
    private func noticeSleep() {
        let slept = timeAsleep()

        guard slept - knownSleep >= Self.shortestSleep else {
            return
        }

        knownSleep = slept
        follow(.woke)
    }

    private func follow(_ happening: PushHappening) {
        guard !isClosed, let now = clock() else {
            return
        }

        let before = decider.phones
        let orders = decider.take(happening, at: now)

        writeDown(at: now)

        // A phone that is gone is out of the file with its wish.
        for case .forget(let phone) in orders {
            log.notice("The phone \(name(of: phone)) took this machine off, was not known for thirty days or did not ask for sixty: it is told nothing any more")
            phones[phone] = nil
            last[phone] = nil
        }

        if decider.phones != before || isFileBehind {
            write()
        }

        carryOut(orders, at: now.wall)
        wait(from: now.steady)
    }

    /// Changes nothing and sends nothing from here on.
    func close() {
        isClosed = true
        waiting?.cancel()

        for sending in sendings.values {
            sending.task.cancel()
        }

        sendings = [:]
    }

    // MARK: What is kept

    /// Makes a change a phone asked for, once the file took it.
    ///
    /// - Returns: Whether it was made.
    func change(_ happening: PushHappening, phones changedPhones: [String: PushPhone]) -> Bool {
        noticeSleep()

        guard !isClosed, !isFileLeftAlone, let now = clock() else {
            return false
        }

        var changed = decider
        let orders = changed.take(happening, at: now)

        if changed.phones != decider.phones || changedPhones != phones || isFileBehind {
            guard write(changed.phones, of: changedPhones) else {
                return false
            }
        }

        decider = changed
        phones = changedPhones
        writeDown(at: now)
        carryOut(orders, at: now.wall)
        wait(from: now.steady)

        return true
    }

    /// Writes what is kept. When it cannot be, it is tried again with the next change: until
    /// then a restart would tell a phone something twice.
    private func write() {
        isFileBehind = !write(decider.phones, of: phones)
    }

    private func write(_ wishes: [PushWish], of phones: [String: PushPhone]) -> Bool {
        guard !isFileLeftAlone else {
            return false
        }

        let error = file.write(wishes.compactMap { wish in phones[wish.phone].map { ($0, wish) } })

        if let error {
            log.error("The phones could not be written to \(file.file.place.push): \(String(cString: strerror(error)))")

            return false
        }

        isFileBehind = false

        return true
    }

    /// Writes down why the decider decided what it did, by the clock a person reads: nothing on a
    /// machine that no phone asks.
    private func writeDown(at now: PushMoment) {
        let count = decider.phones.count
        let news = decider.takeNews()

        guard count > 0 || news.contains(where: \.isAboutAPhone) else {
            return
        }

        record.write(news.flatMap { news in
            news.lines(phoneCount: count).map { (now.wall - (now.steady - news.at), $0) }
        })
    }

    // MARK: What is to be done

    private func carryOut(_ orders: [PushOrder], at now: Int) {
        for order in orders {
            switch order {
            case .send(let need, let phone):
                send(need, to: phone, at: now)

            case .withdraw(let need, let phone):
                sendings.removeValue(forKey: PushDecider.Pair(phone: phone, session: need.session))?.task.cancel()

            case .forget:
                break
            }
        }
    }

    /// Begins to send a phone the message about a need.
    private func send(_ need: PushNeed, to id: String, at now: Int) {
        let pair = PushDecider.Pair(phone: id, session: need.session)

        guard let phone = phones[id], let about = subject(need.session) else {
            return
        }

        let content = PushContent(need, about: about, secret: phone.secret, at: now, waiting: decider.waiting)
        let sealed = message(content, to: phone, topic: need.session)

        tokens += 1

        let token = tokens

        sendings[pair]?.task.cancel()
        sendings[pair] = Sending(need: need, token: token, task: Task { [weak self, sending, log] in
            var outcome: PushOutcome? = .refused

            if let sealed {
                outcome = await PushCourier(sending: sending, log: log).deliver(sealed)
            }

            if let outcome {
                self?.ended(need, to: pair, as: phone, token: token, outcome)
            }
        })
    }

    /// Takes how a sending ended.
    ///
    /// - Parameter sentTo: How the phone was reached as it was sent.
    private func ended(_ need: PushNeed, to pair: PushDecider.Pair, as sentTo: PushPhone, token: Int, _ outcome: PushOutcome) {
        let isCurrent = sendings[pair]?.token == token

        guard !isClosed, isCurrent || (outcome == .sent && sendings[pair]?.need != need), let now = clock() else {
            return
        }

        if isCurrent {
            sendings[pair] = nil
        }

        if let phone = phones[pair.phone], !phone.isReachedOtherwise(than: sentTo) {
            last[pair.phone] = CatalogPushReport.Last(at: now.wall, result: outcome.rawValue)
        }

        log.notice("The phone \(name(of: pair.phone)) and the session \(pair.session), \(need.state.rawValue): \(outcome.rawValue)")
        take(.answered(need, phone: pair.phone, outcome))
    }

    func message(_ content: PushContent, to phone: PushPhone, topic: String) -> PushMessage? {
        do {
            return PushMessage(
                endpoint: phone.endpoint,
                address: phone.address,
                topic: phone.secret.topic(session: topic),
                body: try content.sealed(for: phone.recipient)
            )
        } catch {
            log.error("A message to the phone \(name(of: phone.id)) could not be sealed: \(error)")

            return nil
        }
    }

    // MARK: The wait

    /// Waits until the decider wants to be asked again, in place of the wait before. The
    /// clocks are looked at now and then, as the machine may have been paused; and also while
    /// there is nothing to wait for but a message is on its way, so that a sleep is noticed: the
    /// wait counts the time asleep, and is over when the machine wakes.
    private func wait(from now: Int) {
        waiting?.cancel()
        waiting = nil

        guard decider.nextLook != nil || !sendings.isEmpty else {
            return
        }

        let time = decider.nextLook.map { min(max($0 - now, 0), Self.longestWait) } ?? Self.longestWait

        waiting = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(time), tolerance: Self.waitTolerance)

            if !Task.isCancelled {
                self?.take(.timePassed)
            }
        }
    }

    /// A phone for the log: the name it gave itself, or its id.
    func name(of id: String) -> String {
        phones[id].map { $0.name.isEmpty ? id : $0.name } ?? id
    }
}
