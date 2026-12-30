//
//  PushDesk+Asking.swift
//  Zutto Agent
//

import Foundation
import ZuttoPush
import ZuttoRelay

// What a phone asks of its messages, on the agent's socket: to be told, to be told nothing
// any more, and to be sent one at once. And what a Zutto says of who is at its Mac, which
// holds them.

extension PushDesk {
    /// How long a message the person asked for may take: less than an app waits for an
    /// answer (30 seconds).
    static let testLimit = Duration.seconds(25)

    private static let unwritten = "the phones' file could not be written"

    /// Has a phone told, from now on, in place of what it asked before: done with how its
    /// last message went, 65 with what is wrong, or 74 when the file did not take it, which
    /// then changes nothing.
    func subscribe(_ request: CatalogRequest, revision: Int) -> CatalogReply {
        let phone: PushPhone

        do throws(PushPhone.Refusal) {
            phone = try PushPhone(request.push ?? CatalogPush())
        } catch {
            return .notApplicable(id: request.id, error.message)
        }

        let before = phones[phone.id]

        guard before != nil || phones.count < PushPhone.most else {
            return .notApplicable(id: request.id, "\(PushPhone.most) phones are told already")
        }

        let isReachedAnew = before.map(phone.isReachedOtherwise) ?? false
        let happening = PushHappening.subscribed(
            phone: phone.id,
            states: request.push?.states ?? [],
            delay: request.push?.delay,
            isReachedAnew: isReachedAnew
        )

        guard change(happening, phones: phones.merging([phone.id: phone]) { _, new in new }) else {
            return .cannotWrite(id: request.id, Self.unwritten)
        }

        // How the last message went was of the way before.
        if isReachedAnew {
            last[phone.id] = nil
        }

        if before != phone {
            log.notice("The phone \(name(of: phone.id)) is told of what programs need from now on")
        }

        return .push(id: request.id, CatalogPushReport(last: last[phone.id]), revision: revision)
    }

    /// Has a phone told nothing any more. One that is not known is done, too.
    func unsubscribe(_ request: CatalogRequest, revision: Int) -> CatalogReply {
        let id: String

        do throws(PushPhone.Refusal) {
            id = try PushPhone.id(in: request.push)
        } catch {
            return .notApplicable(id: request.id, error.message)
        }

        guard !isFileLeftAlone else {
            return .cannotWrite(id: request.id, Self.unwritten)
        }

        guard phones[id] != nil else {
            return .done(id: request.id, revision: revision)
        }

        let name = name(of: id)

        guard change(.unsubscribed(phone: id), phones: phones.filter { $0.key != id }) else {
            return .cannotWrite(id: request.id, Self.unwritten)
        }

        last[id] = nil
        log.notice("The phone \(name) is told nothing any more, as it asked")

        return .done(id: request.id, revision: revision)
    }

    /// Takes for how long somebody is at the Mac of a Zutto, from now on.
    ///
    /// Its id has to be a UUID, as every run of the app has one: the decider has a name of its
    /// own for the while in which nobody can have said anything (`PushDecider.start`).
    func presence(_ request: CatalogRequest, revision: Int) -> CatalogReply {
        guard let zutto = request.presence?.zutto.flatMap(UUID.init(uuidString:))?.uuidString else {
            return .notApplicable(id: request.id, "zutto is no UUID")
        }

        guard let seconds = request.presence?.seconds, (0...PushDecider.longestPresence).contains(seconds) else {
            return .notApplicable(id: request.id, "seconds is no number from 0 to \(PushDecider.longestPresence)")
        }

        let idle = request.presence?.idle ?? 0

        guard (0...PushDecider.longestPresence).contains(idle) else {
            return .notApplicable(id: request.id, "idle is no number from 0 to \(PushDecider.longestPresence)")
        }

        take(.present(zutto: zutto, seconds: seconds, idle: idle))

        return .done(id: request.id, revision: revision)
    }

    /// Sends a phone a message at once, tries once, and answers with how that went. A phone
    /// that took this machine off is forgotten, as after any message.
    func test(_ request: CatalogRequest, revision: Int) async -> CatalogReply {
        let id: String

        do throws(PushPhone.Refusal) {
            id = try PushPhone.id(in: request.push)
        } catch {
            return .notApplicable(id: request.id, error.message)
        }

        guard let phone = phones[id], let now = clock() else {
            return .notApplicable(id: request.id, "the phone is not known: it has to ask to be told first")
        }

        let outcome = await tried(PushContent(testAt: now, secret: phone.secret), to: phone)

        // Whoever asked may be gone, and then it is not known what came of it either.
        guard !isClosed, !Task.isCancelled else {
            return .handingOver(id: request.id)
        }

        let report = CatalogPushReport.Last(at: clock() ?? now, result: outcome.rawValue)

        // What came of an address that is not the phone's any more says nothing of it.
        if let current = phones[id], !current.isReachedOtherwise(than: phone) {
            last[id] = report
            take(.answered(nil, phone: id, outcome))
        }

        return .push(id: request.id, CatalogPushReport(last: report), revision: revision)
    }

    private func tried(_ content: PushContent, to phone: PushPhone) async -> PushOutcome {
        guard let sealed = message(content, to: phone, topic: "test") else {
            return .refused
        }

        let answer = await TimeLimit.result(within: Self.testLimit) { [sending] in
            await sending.send(sealed)
        }

        switch answer {
        case .taken: return .sent
        case .unknownAddress: return .unknownAddress
        case .removed: return .removed
        case .noCertificates: return .noCertificates

        case .refused(let why):
            log.error("The message the phone \(name(of: phone.id)) asked for was refused: \(why)")

            return .refused

        case .later(_, let why):
            log.notice("The message the phone \(name(of: phone.id)) asked for did not go: \(why)")

            return .unreachable

        case nil where Task.isCancelled:
            return .unreachable

        case nil:
            log.notice("The message the phone \(name(of: phone.id)) asked for did not go: no answer in time")

            return .unreachable
        }
    }
}
