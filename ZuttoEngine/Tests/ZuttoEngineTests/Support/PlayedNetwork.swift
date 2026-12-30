//
//  PlayedNetwork.swift
//  ZuttoEngineTests
//

import Foundation
import Synchronization

/// A network under `URLSession` that a test plays, for the hosts it said an answer of. What a
/// request had is kept.
nonisolated final class PlayedNetwork: URLProtocol, @unchecked Sendable {
    enum Answer: Sendable {
        case response(Int, headers: [String: String] = [:], body: String = "")
        case redirect(to: URL)
        case failure(URLError.Code)
    }

    struct Seen: Sendable {
        let method: String
        let url: URL
        let headers: [String: String]
        let body: String
    }

    private struct Play {
        var answers: [String: Answer] = [:]
        var seen: [String: [Seen]] = [:]
    }

    private static let play = Mutex(Play())

    /// A host of the test's own that answers so.
    static func host(answering answer: Answer) -> URL {
        let host = UUID().uuidString.lowercased() + ".example"

        play.withLock { $0.answers[host] = answer }

        return URL(string: "https://\(host)")!
    }

    /// What a host was asked, in order.
    static func seen(at url: URL) -> [Seen] {
        play.withLock { $0.seen[url.host() ?? ""] ?? [] }
    }

    override static func canInit(with request: URLRequest) -> Bool {
        true
    }

    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard let url = request.url, let host = url.host() else {
            return
        }

        let seen = Seen(method: request.httpMethod ?? "", url: url, headers: request.allHTTPHeaderFields ?? [:], body: Self.body(of: request))
        let answer = Self.play.withLock { play in
            play.seen[host, default: []].append(seen)

            return play.answers[host] ?? .failure(.cannotFindHost)
        }

        switch answer {
        case .response(let status, let headers, let body):
            client?.urlProtocol(self, didReceive: HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/2", headerFields: headers)!, cacheStoragePolicy: .allowed)
            client?.urlProtocol(self, didLoad: Data(body.utf8))
            client?.urlProtocolDidFinishLoading(self)

        case .redirect(let place):
            let response = HTTPURLResponse(url: url, statusCode: 307, httpVersion: "HTTP/2", headerFields: ["Location": place.absoluteString])!
            var next = request

            next.url = place
            client?.urlProtocol(self, wasRedirectedTo: next, redirectResponse: response)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocolDidFinishLoading(self)

        case .failure(let code):
            client?.urlProtocol(self, didFailWithError: URLError(code))
        }
    }

    override func stopLoading() {}

    /// `URLSession` hands a protocol the body as a stream.
    private static func body(of request: URLRequest) -> String {
        guard let stream = request.httpBodyStream else {
            return String(decoding: request.httpBody ?? Data(), as: UTF8.self)
        }

        var body = Data()
        var buffer = [UInt8](repeating: 0, count: 4_096)

        stream.open()

        while case let count = stream.read(&buffer, maxLength: buffer.count), count > 0 {
            body.append(contentsOf: buffer[..<count])
        }

        stream.close()

        return String(decoding: body, as: UTF8.self)
    }
}
