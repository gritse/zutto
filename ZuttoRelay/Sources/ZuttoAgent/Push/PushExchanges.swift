//
//  PushExchanges.swift
//  Zutto Agent
//

import Foundation
import Synchronization

/// The tries of a `PushSender` that are under way: takes what its session says of each, and
/// hands the answer to whoever waits for it.
nonisolated final class PushExchanges: NSObject, URLSessionDataDelegate {
    /// The most that is read of an answer. A problem is a few hundred bytes.
    static let answerLimit = 16 << 10

    /// A try under way.
    private struct Exchange {
        let continuation: CheckedContinuation<PushAnswer, Never>
        var body = Data()
    }

    private struct State {
        var underWay: [Int: Exchange] = [:]

        /// The answers of tasks that ended before anybody waited for them, as one that
        /// was cancelled at once.
        var early: [Int: PushAnswer] = [:]
    }

    private let state = Mutex(State())

    /// Notes who waits for a task's answer, and begins the task.
    func begin(_ task: URLSessionTask, _ continuation: CheckedContinuation<PushAnswer, Never>) {
        let early = state.withLock { state -> PushAnswer? in
            guard let early = state.early.removeValue(forKey: task.taskIdentifier) else {
                state.underWay[task.taskIdentifier] = Exchange(continuation: continuation)

                return nil
            }

            return early
        }

        if let early {
            continuation.resume(returning: early)
        } else {
            task.resume()
        }
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        // The redirect itself is the answer then.
        completionHandler(nil)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        let isFull = state.withLock { state in
            guard var exchange = state.underWay[dataTask.taskIdentifier] else {
                return true
            }

            exchange.body.append(data.prefix(Self.answerLimit - exchange.body.count))
            state.underWay[dataTask.taskIdentifier] = exchange

            return exchange.body.count >= Self.answerLimit
        }

        if isFull {
            dataTask.cancel()
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        let exchange = state.withLock { state -> Exchange? in
            guard let exchange = state.underWay.removeValue(forKey: task.taskIdentifier) else {
                state.early[task.taskIdentifier] = Self.answer(to: task, body: Data(), error: error)

                return nil
            }

            return exchange
        }

        exchange?.continuation.resume(returning: Self.answer(to: task, body: exchange?.body ?? Data(), error: error))
    }

    /// What came of a try. An answer whose body was too long, or broke off, still has a
    /// status, but its body is not read as a problem.
    private static func answer(to task: URLSessionTask, body: Data, error: (any Error)?) -> PushAnswer {
        guard let response = task.response as? HTTPURLResponse else {
            return .later(after: nil, why: error.map(words(of:)) ?? "no answer")
        }

        return PushAnswer(
            status: response.statusCode,
            contentType: response.value(forHTTPHeaderField: "Content-Type"),
            retryAfter: response.value(forHTTPHeaderField: "Retry-After"),
            body: error == nil ? body : Data()
        )
    }

    /// An error for the log: its number and the system's words, which name a host at most.
    /// Never the error whole, which has the request's URL and what else the system put there.
    private static func words(of error: any Error) -> String {
        let error = error as NSError

        return "\(error.domain) \(error.code): \(error.localizedDescription)"
    }
}
