//
//  PushFile.swift
//  ZuttoEngine
//

internal import ZuttoProtocol

/// `push.json`: whether the person wants to be told, of what, and what the server was told
/// last.
///
///     {"format":1,"on":true,"registered":{"at":1798570000000,"body":"<SHA-256, base64url>","refresh_after":86400},"states":["blocked"]}
///
/// **A field that is added later has to be optional**, here and in `registered`: a file from
/// before does not have it, and one that is not read says that nobody is to be told.
nonisolated struct PushFile: Codable, Equatable, Sendable {
    /// What a registration was that the server stored.
    struct Registered: Codable, Equatable, Sendable {
        /// When, in milliseconds since 1970, by the phone's clock.
        var at: Int

        /// What tells it from another one (`PushRegistration.mark`).
        var body: String

        /// After how many seconds the server wants to be told again.
        var refreshAfter: Int

        private enum CodingKeys: String, CodingKey {
            case at
            case body
            case refreshAfter = "refresh_after"
        }

        /// Whether it is time to tell the server again. Also when the phone's clock was
        /// set back meanwhile, as nobody knows then how long it was.
        func isOver(at now: Int) -> Bool {
            now < at || now - max(at, 0) >= refreshAfter * 1_000
        }
    }

    /// Of what the person is told unless they say otherwise: a program that needs them.
    static let standardStates = ["blocked"]

    /// The other states they can want to be told of.
    static let failed = "error"
    static let finished = "done"

    /// All of them.
    static let states = standardStates + [failed, finished]

    var format = KeptFormat.current
    var on = false

    /// The states of a program the person wants to be told of, as an agent takes them.
    var states = standardStates

    /// By which rules the agents decide when; missing while they are the usual ones.
    var rules: CatalogPushRules?

    var registered: Registered?

    /// What the machines' agents took last, so that a machine that is not connected is known to
    /// tell this phone: by the phone's id for it, what tells one word from another
    /// (`PushAgent.Word.mark`), and when. Missing in a file from before anybody was told.
    var told: [String: Told]?

    /// That an agent took this phone.
    struct Told: Codable, Equatable, Sendable {
        /// When it did last, to the day, in milliseconds since 1970 by the phone's clock.
        var at: Int

        var mark: String

        /// What tells the rules it took from others; missing in a file from before, and of an agent
        /// that knows none.
        var rules: String?

        /// How long the time stays as it is while the agent takes the same again: a day.
        static let step = 24 * 3_600_000
    }
}
