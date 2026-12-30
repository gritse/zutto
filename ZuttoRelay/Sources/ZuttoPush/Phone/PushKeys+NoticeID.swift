//
//  PushKeys+NoticeID.swift
//  Zutto
//

import Foundation

public nonisolated extension PushKeys {
    /// What the system calls the notification about a session of this machine, so that the
    /// app can take it away once the person looked at the tab: the name the server gives
    /// Apple for it (`apns-collapse-id`), which iOS makes the notification's identifier,
    ///
    ///     base64url(SHA-256(phone ‖ topic))
    ///
    /// each part as text. How it is made is for good, as on the server.
    ///
    /// - Returns: 43 characters.
    func noticeID(session: String) -> String {
        Data(SHA256.hash(data: Data((phone.uuidString + secret.topic(session: session)).utf8))).base64URL
    }
}
