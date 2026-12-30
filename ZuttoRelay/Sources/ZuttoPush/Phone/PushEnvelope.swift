//
//  PushEnvelope.swift
//  Zutto
//

import Foundation

/// What stands beside the harmless text in a message as Apple or Google hand it to the
/// phone: which of the phone's keys opens it, and the sealed body.
///
/// ```
/// {"aps":{…},"m":"<the body, base64url>","s":"5C0D…","v":1}
/// ```
///
/// Whoever passes a message on can write all of it, so it proves nothing: only a body that
/// opens does.
public nonisolated struct PushEnvelope: Equatable, Sendable {
    /// The number of this envelope.
    static let version = 1

    /// The phone's id for the machine the message is from (`PushKeys.phone`).
    public let phone: UUID

    /// The sealed message.
    public let body: Data

    /// The envelope in what a notification came with (`userInfo`), or `nil` when there is
    /// none, or one of a version this build does not know.
    public init?(_ payload: [AnyHashable: Any]) {
        guard payload["v"] as? Int == Self.version,
              let phone = (payload["s"] as? String).flatMap(UUID.init(uuidString:)),
              let body = (payload["m"] as? String).flatMap(Data.init(base64URL:))
        else {
            return nil
        }

        self.phone = phone
        self.body = body
    }
}
