//
//  CatalogPushReport.swift
//  Zutto
//

/// What the agent answers a phone about its messages, with `push_subscribe` and
/// `push_test`: how the last one went, or nothing when there was none; and with `push_log`
/// why each was sent or not.
///
/// ```
/// {"last":{"at":1798570000000,"result":"sent"}}
/// {"log":["2026-12-30 22:42:45.731 +0000  1C2D99AB blocked  sent     phone 5C0D1E2F"]}
/// ```
public nonisolated struct CatalogPushReport: Codable, Equatable, Sendable {
    /// How a message to the phone went.
    public struct Last: Codable, Equatable, Sendable {
        /// When that was known, in milliseconds since 1970, by the machine's clock.
        public var at: Int

        /// `sent`, `unknown_address`, `removed`, `refused`, `unreachable` or
        /// `no_certificates`. A phone that does not know a word says that it did not
        /// arrive.
        public var result: String

        public init(at: Int, result: String) {
            self.at = at
            self.result = result
        }
    }

    public var last: Last?

    /// The last lines of what the agent decided, the newest at the end, for a person to read:
    /// no program reads them.
    public var log: [String]?

    public init(last: Last? = nil, log: [String]? = nil) {
        self.last = last
        self.log = log
    }
}
