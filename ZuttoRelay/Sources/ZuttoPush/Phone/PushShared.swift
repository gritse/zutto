//
//  PushShared.swift
//  Zutto
//

import Foundation

/// What a phone keeps to be told anything, as the one keychain item that the app writes and
/// its extension, which opens a message while the app is not running, reads:
///
/// ```
/// {"device":{"id":"7C9E…","secret":"…"},"format":1,"leaving":[{"id":"1F0A…","secret":"…"}],
///  "machines":[{"address":"…","key":"…","machine":"5B1D…","name":"Workshop","phone":"5C0D…","reached":"…","secret":"…"}]}
/// ```
///
/// Bytes are base64url without padding. The names and types are for good, as an app that is
/// updated reads what the one before it wrote. **A field that is added later has to be
/// optional**: an item from before does not have it, and one that is not read at all costs
/// every key in it.
public nonisolated struct PushShared: Codable, Equatable, Sendable {
    /// The number of this format. An item with a higher one is a newer app's.
    public static let format = 1

    /// What the item is kept under in the keychain, for good.
    public static let service = "Zutto"
    public static let account = "push"

    /// A registration at the server that passes messages on, by the phone's own id for it.
    public struct Device: Codable, Equatable, Sendable {
        public let id: UUID

        /// What shows the server that whoever changes the registration is who made it: 32
        /// random bytes, as every secret here.
        public let secret: PushSecret

        public init(id: UUID, secret: PushSecret) {
            self.id = id
            self.secret = secret
        }
    }

    /// What the phone has for one machine.
    public struct Machine: Codable, Equatable, Sendable {
        /// The machine, by the app's id for it.
        public let machine: String

        /// What the person calls it: a message does not say it.
        public var name: String

        /// The phone's id for the machine, which a message names its keys by.
        public let phone: UUID

        /// How the machine was reached as these keys were made, in a form that only the app
        /// makes and compares: reached otherwise, it may be another computer, which must not
        /// go on under them.
        public let reached: String

        /// Where the server takes that machine's messages, 32 random bytes. It is kept as
        /// a secret: whoever has it can make the phone show the harmless text.
        public var address: PushSecret

        /// The private key's bytes (`PushKeys.privateKeyBytes`).
        public let key: Data

        /// What the phone and the machine share.
        public let secret: PushSecret

        public init(machine: String, name: String, reached: String, address: PushSecret, keys: PushKeys) {
            self.machine = machine
            self.name = name
            self.reached = reached
            self.address = address
            phone = keys.phone
            key = keys.privateKeyBytes
            secret = keys.secret
        }

        /// The keys that open the machine's messages, or `nil` when they are none.
        public var keys: PushKeys? {
            try? PushKeys(phone: phone, privateKey: key, secret: secret)
        }

        private enum CodingKeys: String, CodingKey {
            case machine
            case name
            case phone
            case reached
            case address
            case key
            case secret
        }

        public init(from decoder: any Decoder) throws {
            let fields = try decoder.container(keyedBy: CodingKeys.self)

            machine = try fields.decode(String.self, forKey: .machine)
            name = try fields.decode(String.self, forKey: .name)
            phone = try fields.decode(UUID.self, forKey: .phone)
            reached = try fields.decode(String.self, forKey: .reached)
            address = try fields.decode(PushSecret.self, forKey: .address)
            secret = try fields.decode(PushSecret.self, forKey: .secret)

            guard let key = try Data(base64URL: fields.decode(String.self, forKey: .key)) else {
                throw DecodingError.dataCorruptedError(forKey: .key, in: fields, debugDescription: "no base64url")
            }

            self.key = key
        }

        public func encode(to encoder: any Encoder) throws {
            var fields = encoder.container(keyedBy: CodingKeys.self)

            try fields.encode(machine, forKey: .machine)
            try fields.encode(name, forKey: .name)
            try fields.encode(phone, forKey: .phone)
            try fields.encode(reached, forKey: .reached)
            try fields.encode(address, forKey: .address)
            try fields.encode(key.base64URL, forKey: .key)
            try fields.encode(secret, forKey: .secret)
        }
    }

    public private(set) var format = PushShared.format

    /// The registration messages come by; `nil` while the person wants none.
    public var device: Device?

    /// Registrations that are to be ended and that the server did not say it ended.
    public var leaving: [Device]

    public var machines: [Machine]

    public init(device: Device? = nil, leaving: [Device] = [], machines: [Machine] = []) {
        self.device = device
        self.leaving = leaving
        self.machines = machines
    }

    /// What the item says, or `nil` when it is none this build can read.
    public init?(reading item: Data) {
        guard let shared = try? JSONDecoder().decode(PushShared.self, from: item), shared.format == Self.format else {
            return nil
        }

        self = shared
    }

    /// The machine whose messages name this id.
    public func machine(phone: UUID) -> Machine? {
        machines.first { $0.phone == phone }
    }
}
