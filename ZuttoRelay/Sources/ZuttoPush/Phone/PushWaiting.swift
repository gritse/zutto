//
//  PushWaiting.swift
//  Zutto
//

import Foundation

/// How many tabs of each machine need the person, as far as the phone knows: the number on
/// the app's icon is their sum. App and extension both keep it, as the one other keychain item
/// they share:
///
/// ```
/// {"format":1,"machines":{"5C0D…":{"at":1798570000000,"count":2,"heard":1798570001000}}}
/// ```
///
/// A machine stands in it by the phone's id for it (`PushKeys.phone`). So one that was
/// removed, or that is reached otherwise and may be another computer, counts no more by itself:
/// whoever reads the numbers names the ids there are.
///
/// Each message says the number of its machine. The app knows better while it is connected to
/// one, and says so. If both write at the same moment, one of the two is lost until the next
/// message or the next time the app is opened.
///
/// A field that is added later has to be optional, as in `PushShared`.
public nonisolated struct PushWaiting: Codable, Equatable, Sendable {
    public static let format = 1

    /// What the item is kept under in the keychain, beside `PushShared`, for good.
    public static let account = "waiting"

    /// What is known of one machine.
    struct Known: Codable, Equatable, Sendable {
        /// When its last message was made that said a number, in milliseconds since 1970, by
        /// its own clock; missing for a machine of which only the app said one.
        var at: Int?

        var count: Int

        /// When the phone last heard the number, from a message or in the machine's list, in
        /// milliseconds since 1970 by its own clock, to the hour; missing in an item from
        /// before that was kept, whose numbers count from when the app is opened next.
        var heard: Int?
    }

    public private(set) var format = PushWaiting.format

    /// By the phone's ids for the machines, as UUIDs in capitals.
    private(set) var machines: [String: Known] = [:]

    public init() {}

    /// What the item says. One that cannot be read says nothing, and is written over: the
    /// numbers are told anew.
    public init(reading item: Data?) {
        let read = item.flatMap { try? JSONDecoder().decode(PushWaiting.self, from: $0) }

        self = read.flatMap { $0.format == Self.format ? $0 : nil } ?? PushWaiting()
    }

    /// What the item is to say.
    public var bytes: Data? {
        let encoder = JSONEncoder()

        encoder.outputFormatting = .sortedKeys

        return try? encoder.encode(self)
    }

    /// Takes the number a message says of its machine, unless one that was made later said
    /// another: messages can arrive in any order. A time far ahead of now is of a clock that
    /// was wrong, and keeps no message of the clock that is right out.
    ///
    /// - Parameter now: Milliseconds since 1970, by the phone's clock.
    /// - Returns: Whether it was taken.
    mutating func take(_ content: PushContent, from phone: UUID, now: Int) -> Bool {
        guard let count = content.waiting else {
            return false
        }

        if let last = machines[phone.uuidString]?.at, content.at < last, last < now + Self.longestAhead {
            return false
        }

        machines[phone.uuidString] = Known(at: content.at, count: min(max(count, 0), Self.most), heard: now)

        return true
    }

    /// Takes what the app sees in the lists of the machines it is connected to, as it is
    /// opened and while it is open. The time of a machine's last message stays, as it is by
    /// another clock.
    ///
    /// A number that was heard more than a day ago counts no more, unless its machine is
    /// connected: one that was switched off for good would keep it on the icon for ever. The next
    /// message, or the next connection, says the true one.
    ///
    /// - Parameters:
    ///   - counts: The numbers, by the phone's ids for the machines.
    ///   - phones: The ids there are. The others count no more.
    ///   - now: Milliseconds since 1970, by the phone's clock.
    public mutating func take(_ counts: [UUID: Int], among phones: some Sequence<UUID>, now: Int) {
        let listed = Set(phones.map(\.uuidString))

        machines = machines.filter { listed.contains($0.key) }

        for (phone, count) in counts where listed.contains(phone.uuidString) {
            let before = machines[phone.uuidString]

            // To the hour, so that the same number is not written again each time.
            if before?.count == count, let heard = before?.heard, 0..<3_600_000 ~= now - heard {
                continue
            }

            machines[phone.uuidString] = Known(at: before?.at, count: count, heard: now)
        }

        let connected = Set(counts.keys.map(\.uuidString))

        for (phone, known) in machines where !connected.contains(phone) {
            // Without a time, or by a clock that was set back, it counts from now.
            guard let heard = known.heard, heard <= now else {
                machines[phone]?.heard = now

                continue
            }

            if now - heard >= Self.longestHeard {
                machines[phone]?.count = 0
            }
        }
    }

    /// The number on the icon: of the machines there are.
    public func sum(among phones: some Sequence<UUID>) -> Int {
        Set(phones.map(\.uuidString)).reduce(0) { $0 + (machines[$1]?.count ?? 0) }
    }

    /// How long a number counts that no message and no list said again, in milliseconds: a day.
    static let longestHeard = 24 * 3_600_000

    /// How far ahead of the phone's a machine's clock is believed, in milliseconds.
    static let longestAhead = 3_600_000

    /// The most tabs a machine can have is far below: a machine that says more is not made
    /// to break the sum.
    static let most = 9_999
}
