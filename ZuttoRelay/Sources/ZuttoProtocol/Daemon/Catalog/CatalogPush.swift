//
//  CatalogPush.swift
//  Zutto
//

/// What a phone hands the agent of a machine, to be told when a program there needs the
/// person: with `push_subscribe` all of it, with `push_unsubscribe` and `push_test` its
/// `phone` alone.
///
/// ```
/// {"address":"…","delay":10,"endpoint":"https://push.zutto.sh/v1/push","key":"…","name":"iPhone","phone":"5C0D…",
///  "scheme":"hpke-p384-psk","secret":"…","states":["blocked"]}
/// ```
///
/// Every field can be missing, and which one is wrong is the agent's to say (65). Their
/// types are for good: a line with another one cannot be read at all, and is answered
/// without the request's `id`. `rules` alone is forgiving.
///
/// Three of its fields are secret: `address`, with which the server finds the phone, `key`
/// and `secret`. Printed or written to a log, it says nothing of itself.
public nonisolated struct CatalogPush: Codable, Equatable, Sendable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    /// The one way to seal a message there is (`ZuttoPush`).
    public static let hpkeP384 = "hpke-p384-psk"

    /// The phone's id for this machine, a UUID that the phone made: another one for each
    /// machine. The same one takes the place of what it asked before.
    public var phone: String?

    /// What the phone is called, for the agent's log.
    public var name: String?

    /// Where the server takes messages, an `https` URL.
    public var endpoint: String?

    /// The phone's address for this machine there: 32 bytes as base64url without padding,
    /// as `key` and `secret` are written.
    public var address: String?

    /// How a message is sealed: `hpkeP384`. Another word is refused, so that a phone can
    /// offer another way first.
    public var scheme: String?

    /// The phone's public key for this machine, a point of P-384, uncompressed, 97 bytes.
    public var key: String?

    /// What the phone and this machine share, 32 bytes.
    public var secret: String?

    /// The states of a program it wants to be told of, by their names: `blocked`, `error`
    /// and `done`. None is none; a word that is not known is kept and does nothing.
    public var states: [String]?

    /// How long a state has to last before it is told, in seconds: 0 to 600, and 10 when it
    /// is left out.
    public var delay: Int?

    /// When it is to be told of them. Without any the agent goes by its own (`usual`).
    public var rules: CatalogPushRules?

    public init(
        phone: String? = nil,
        name: String? = nil,
        endpoint: String? = nil,
        address: String? = nil,
        scheme: String? = nil,
        key: String? = nil,
        secret: String? = nil,
        states: [String]? = nil,
        delay: Int? = nil,
        rules: CatalogPushRules? = nil
    ) {
        self.phone = phone
        self.name = name
        self.endpoint = endpoint
        self.address = address
        self.scheme = scheme
        self.key = key
        self.secret = secret
        self.states = states
        self.delay = delay
        self.rules = rules
    }

    public var description: String {
        "CatalogPush"
    }

    public var debugDescription: String {
        description
    }

    public var customMirror: Mirror {
        Mirror(self, children: [])
    }

    private enum CodingKeys: String, CodingKey {
        case phone
        case name
        case endpoint
        case address
        case scheme
        case key
        case secret
        case states
        case delay
        case rules
    }
}
