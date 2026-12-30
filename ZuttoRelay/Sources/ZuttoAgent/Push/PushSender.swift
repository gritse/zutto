//
//  PushSender.swift
//  Zutto Agent
//

import Foundation

/// Hands messages to the server with `URLSession`, one session for as long as it lives.
///
/// It follows no redirect, as where a message goes is the phone's word and the phone's
/// address must not travel to another host, keeps no cookie, cache or credential, and names neither the program's version nor
/// the person's languages, which the system would add. Of an answer it reads its beginning
/// alone (`PushExchanges`).
///
/// **On Linux it must live until the process ends.** Foundation there (6.4.4, with libcurl
/// 8.11 or later) ends the whole process, with no way to catch it, when a session that spoke
/// HTTPS goes (https://github.com/swiftlang/swift-corelibs-foundation/pull/5491). So only
/// `PushProgram` has one there, a process for one message, which leaves without letting go of
/// it.
nonisolated final class PushSender: PushSending {
    /// How long the server may say nothing, and how long a try takes at most. The server
    /// itself waits up to 10 s for Apple or Google.
    static let quietLimit: TimeInterval = 15
    static let limit: TimeInterval = 20

    private let session: URLSession
    private let exchanges = PushExchanges()
    private let limit: TimeInterval

    init(limit: TimeInterval = PushSender.limit) {
        self.limit = limit

        let configuration = URLSessionConfiguration.ephemeral

        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        configuration.urlCredentialStorage = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = min(Self.quietLimit, limit)
        configuration.timeoutIntervalForResource = limit
        configuration.httpAdditionalHeaders = ["User-Agent": "Zutto", "Accept": "application/problem+json", "Accept-Language": "en"]

        session = URLSession(configuration: configuration, delegate: exchanges, delegateQueue: nil)
    }

    func send(_ message: PushMessage) async -> PushAnswer {
        let task = session.dataTask(with: message.request)

        // Foundation on Linux (6.4.4) does not hold a try to `timeoutIntervalForResource`: a
        // server that sends a byte now and then would keep it for good.
        let stop = Task { [limit] in
            try await Task.sleep(for: .seconds(limit))
            task.cancel()
        }

        defer {
            stop.cancel()
        }

        return await withTaskCancellationHandler {
            await withCheckedContinuation { exchanges.begin(task, $0) }
        } onCancel: {
            task.cancel()
        }
    }
}
