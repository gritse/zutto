//
//  PushFile.swift
//  Zutto Agent
//

import Foundation
import ZuttoRelay

/// The phones in their file (`CatalogPlace.push`), with what each wants and what it was told.
///
/// ```
/// {"format":1,"phones":[{"address":"…","asked":1798569000000,"endpoint":"https://…","key":"…",
///   "missing_since":1798570000000,"name":"iPhone","phone":"5C0D…","rules":{…},"scheme":"hpke-p384-psk","secret":"…","since":{"blocked":1798569000000},
///   "states":["blocked"],"told":{"<session>":{"<record>":{"blocked":1798569990000}}}}]}
/// ```
///
/// It is written as the catalog is (`CatalogFile.replace`): for the person alone from the
/// start, as who has an address can send the phone something, and always whole. A file of a
/// later format is never written over, as a newer agent's phones would be lost to an older
/// one. One that cannot be read is no phones and is written anew with the next change: each
/// phone asks again when it connects. One that is there and cannot be opened is left alone
/// as well: what is in it is not known.
///
/// It grows by fields, without another `format`: an agent that does not know one leaves it
/// out when it writes. `format` rises only when an agent from before would take the rest for
/// something it is not.
nonisolated struct PushFile: Sendable {
    /// The format this agent writes and the only one it reads.
    static let format = 1

    /// What a file has.
    enum Contents {
        case phones([(PushPhone, PushWish)])

        /// It is of a later format, which this agent leaves as it is.
        case later(Int)

        /// It is there and cannot be opened, for this error of the system's.
        case closed(Int32)

        /// It was opened, and makes no sense.
        case unreadable
    }

    private struct Whole: Codable {
        var format: Int
        var phones: [Entry]
    }

    /// A phone in the file: what it handed over, and beside it what the agent keeps of it.
    private struct Entry: Codable {
        var push: CatalogPush
        var kept: Kept

        init(push: CatalogPush, kept: Kept) {
            self.push = push
            self.kept = kept
        }

        init(from decoder: any Decoder) throws {
            push = try CatalogPush(from: decoder)
            kept = try Kept(from: decoder)
        }

        func encode(to encoder: any Encoder) throws {
            try push.encode(to: encoder)
            try kept.encode(to: encoder)
        }
    }

    private struct Kept: Codable {
        var since: [String: Int]?
        var told: PushWish.Told?
        var missingSince: Int?
        var asked: Int?

        enum CodingKeys: String, CodingKey {
            case since
            case told
            case missingSince = "missing_since"
            case asked
        }
    }

    let file: CatalogFile

    /// What the file has: nothing where there is none.
    func read() -> Contents {
        let descriptor = open(file.place.push, O_RDONLY | O_CLOEXEC)

        guard descriptor >= 0 else {
            return errno == ENOENT ? .phones([]) : .closed(errno)
        }

        guard let data = try? FileHandle(fileDescriptor: descriptor, closeOnDealloc: true).readToEnd() ?? Data() else {
            return .closed(EIO)
        }

        struct Format: Decodable {
            let format: Int
        }

        guard let format = try? JSONDecoder().decode(Format.self, from: data).format else {
            return .unreadable
        }

        guard format <= Self.format else {
            return .later(format)
        }

        guard let whole = try? JSONDecoder().decode(Whole.self, from: data) else {
            return .unreadable
        }

        var ids: Set<String> = []

        return .phones(whole.phones.compactMap { entry in
            guard let phone = try? PushPhone(entry.push), ids.insert(phone.id).inserted else {
                return nil
            }

            let wish = PushWish(
                phone: phone.id,
                states: entry.push.states ?? [],
                rules: entry.push.rules,
                since: entry.kept.since ?? [:],
                told: entry.kept.told ?? [:],
                missingSince: entry.kept.missingSince,
                asked: entry.kept.asked
            )

            return (phone, wish)
        })
    }

    /// Writes the phones over the file.
    ///
    /// - Returns: The system's error when it could not.
    func write(_ phones: [(PushPhone, PushWish)]) -> Int32? {
        let entries = phones.map { phone, wish in
            Entry(
                push: phone.handed(wanting: wish),
                kept: Kept(since: wish.since, told: wish.told.isEmpty ? nil : wish.told, missingSince: wish.missingSince, asked: wish.asked)
            )
        }
        let encoder = JSONEncoder()

        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]

        guard let data = try? encoder.encode(Whole(format: Self.format, phones: entries)) else {
            return EINVAL
        }

        return file.replace(file.place.push, with: Array(data) + [UInt8(ascii: "\n")])
    }
}
