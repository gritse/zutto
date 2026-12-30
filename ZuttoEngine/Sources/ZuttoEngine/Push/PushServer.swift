//
//  PushServer.swift
//  ZuttoEngine
//

internal import Foundation
internal import os
internal import ZuttoPush

/// The server that passes messages on, over the system's `URLSession`: the only place where
/// the engine speaks to anything but the person's machines.
///
/// It follows no redirect, as a registration's secret must not travel to another host, and
/// keeps no cookie, cache or credential. It names neither the app's version nor the person's
/// languages, which the system would add.
nonisolated final class PushServer: PushServing {
    /// How long a request may take.
    static let limit: TimeInterval = 15

    private let root: URL
    private let session: URLSession

    /// - Parameters:
    ///   - root: Where the server is.
    ///   - protocols: What a test plays the network with.
    init(root: URL = PushHost.root, protocols: [AnyClass] = []) {
        self.root = root

        let configuration = Self.configuration

        if !protocols.isEmpty {
            configuration.protocolClasses = protocols
        }

        session = URLSession(configuration: configuration)
    }

    /// A session that keeps nothing.
    static var configuration: URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral

        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        configuration.urlCredentialStorage = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = Self.limit
        configuration.timeoutIntervalForResource = Self.limit
        configuration.httpAdditionalHeaders = ["User-Agent": "Zutto", "Accept": "application/json, application/problem+json", "Accept-Language": "en"]

        return configuration
    }

    deinit {
        session.finishTasksAndInvalidate()
    }

    func register(_ registration: PushRegistration, as device: PushShared.Device) async -> PushServerAnswer {
        var request = request("PUT", for: device)

        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = registration.body

        return await answer(to: request)
    }

    func end(_ device: PushShared.Device) async -> PushServerAnswer {
        await answer(to: request("DELETE", for: device))
    }

    /// The secret is a header and never a part of the URL, which logs and the texts of
    /// errors show.
    private func request(_ method: String, for device: PushShared.Device) -> URLRequest {
        var request = URLRequest(url: root.appending(path: "v1/devices/\(device.id.uuidString)"))

        request.httpMethod = method
        request.setValue("Bearer \(device.secret.text)", forHTTPHeaderField: "Authorization")

        return request
    }

    private func answer(to request: URLRequest) async -> PushServerAnswer {
        let method = request.httpMethod ?? ""

        do {
            let (body, response) = try await session.data(for: request, delegate: NoRedirects())

            guard let response = response as? HTTPURLResponse else {
                return .noAnswer
            }

            let answer = PushServerAnswer(
                status: response.statusCode,
                contentType: response.value(forHTTPHeaderField: "Content-Type"),
                retryAfter: response.value(forHTTPHeaderField: "Retry-After"),
                body: body
            )

            EngineLog.push.notice("The push server answered \(method, privacy: .public) with \(response.statusCode, privacy: .public): \(String(describing: answer), privacy: .public)")

            return answer
        } catch {
            // Its number alone: the error whole has the request's URL.
            let error = error as NSError

            EngineLog.push.notice("The push server did not answer \(method, privacy: .public): \(error.domain, privacy: .public) \(error.code, privacy: .public)")

            return .noAnswer
        }
    }

    /// Has the redirect itself be the answer.
    private final class NoRedirects: NSObject, URLSessionTaskDelegate {
        func urlSession(
            _ session: URLSession,
            task: URLSessionTask,
            willPerformHTTPRedirection response: HTTPURLResponse,
            newRequest request: URLRequest,
            completionHandler: @escaping @Sendable (URLRequest?) -> Void
        ) {
            completionHandler(nil)
        }
    }
}
