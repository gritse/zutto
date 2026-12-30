//
//  PushServer.swift
//  ZuttoTests
//

import Foundation
import Synchronization
@testable import ZuttoRelay

/// Plays the server that passes messages on: it listens on a free port of 127.0.0.1, notes
/// each request it is sent, and answers it as the test says, over plain HTTP. Each
/// connection is answered once and closed, on a thread of its own, which waits as a thread of
/// a server may.
nonisolated final class PushServer: Sendable {
    /// What it does with a request.
    enum Reply: Sendable {
        /// Answers with a status, some headers and a body.
        case answer(Int, headers: [String: String] = [:], body: String = "")

        /// Says nothing, for as long as the client waits.
        case nothing

        /// Closes the connection without a word.
        case hangUp

        /// Answers, and then sends one byte of the body every now and then.
        case dripping

        /// Answers with a body that does not end.
        case endless

        /// The server's own answer to what went wrong.
        static func problem(_ status: Int, _ code: String, headers: [String: String] = [:]) -> Reply {
            .answer(
                status,
                headers: headers.merging(["Content-Type": "application/problem+json"]) { own, _ in own },
                body: #"{"type":"about:blank","status":\#(status),"code":"\#(code)"}"#
            )
        }
    }

    /// A request as it arrived.
    struct Request: Sendable {
        let line: String
        let headers: [String: String]
        let body: Data
    }

    private struct State {
        var replies: [Reply]
        var requests: [Request] = []
        var isClosed = false
    }

    private let listening: Int32
    private let port: UInt16
    private let state: Mutex<State>

    /// Says that it listens no more.
    private let ended = DispatchSemaphore(value: 0)

    /// - Parameter replies: What it does with each request, the last of them with every one
    ///   after it.
    init(_ replies: Reply...) throws {
        state = Mutex(State(replies: replies))

        let descriptor = socket(AF_INET, Self.stream, 0)
        var address = Self.address(port: 0)
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)

        let isBound = withUnsafeMutablePointer(to: &address) { address in
            address.withMemoryRebound(to: sockaddr.self, capacity: 1) { address in
                bind(descriptor, address, length) == 0 && listen(descriptor, 64) == 0 && getsockname(descriptor, address, &length) == 0
            }
        }

        listening = descriptor
        port = UInt16(bigEndian: address.sin_port)

        guard isBound, DescriptorFlags.setCloseOnExec(listening) else {
            throw SessionSocketError.failed(call: "bind", errno: errno)
        }

        Thread.detachNewThread { [self] in
            serve()
        }
    }

    private static var stream: Int32 {
        numericCast(SOCK_STREAM)
    }

    /// Where it takes messages.
    var endpoint: URL {
        URL(string: "http://127.0.0.1:\(port)/v1/push")!
    }

    /// Every request so far, in order.
    var requests: [Request] {
        state.withLock { $0.requests }
    }

    /// Ends it, and returns once nobody listens on its port, which refuses connections from
    /// then on. The thread that accepts closes the socket itself: closed here, its number
    /// could be another server's by the time that thread uses it again.
    func close() {
        state.withLock { $0.isClosed = true }

        // One more connection, for the thread to look.
        let last = socket(AF_INET, Self.stream, 0)
        var address = Self.address(port: port)

        _ = withUnsafePointer(to: &address) { address in
            address.withMemoryRebound(to: sockaddr.self, capacity: 1) { address in
                Platform.connect(last, address, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }

        ended.wait()
        Platform.close(last)
    }

    private static func address(port: UInt16) -> sockaddr_in {
        var address = sockaddr_in()

        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = port.bigEndian
        address.sin_addr.s_addr = UInt32(0x7F00_0001).bigEndian

        return address
    }

    // MARK: Serving

    private func serve() {
        defer {
            Platform.close(listening)
            ended.signal()
        }

        while true {
            let connection = Platform.accept(listening)

            guard !state.withLock({ $0.isClosed }) else {
                if connection >= 0 {
                    Platform.close(connection)
                }

                return
            }

            guard connection >= 0 else {
                continue
            }

            DescriptorFlags.setCloseOnExec(connection)
            _ = DescriptorFlags.setNoSigPipe(connection)

            Thread.detachNewThread { [self] in
                answer(connection)
                Platform.close(connection)
            }
        }
    }

    private func answer(_ connection: Int32) {
        guard let request = Self.read(connection) else {
            return
        }

        let reply = state.withLock { state in
            state.requests.append(request)

            return state.replies.count > 1 ? state.replies.removeFirst() : state.replies[0]
        }

        switch reply {
        case .answer(let status, let headers, let body):
            let lines = headers.map { "\($0.key): \($0.value)\r\n" }.sorted().joined()

            Self.write("HTTP/1.1 \(status) Said\r\n\(lines)Content-Length: \(body.utf8.count)\r\nConnection: close\r\n\r\n\(body)", to: connection)

        case .nothing:
            // Until the client gives up.
            var byte: UInt8 = 0

            while Platform.read(connection, &byte, 1) > 0 {}

        case .hangUp:
            break

        case .dripping:
            Self.write("HTTP/1.1 404 Said\r\nContent-Type: application/problem+json\r\nConnection: close\r\n\r\n", to: connection)

            while Self.write(" ", to: connection) {
                usleep(50_000)
            }

        case .endless:
            Self.write("HTTP/1.1 404 Said\r\nContent-Type: application/problem+json\r\nConnection: close\r\n\r\n", to: connection)

            while Self.write(String(repeating: " ", count: 4_096), to: connection) {}
        }
    }

    /// Reads one request, with as much of a body as it says it has.
    private static func read(_ connection: Int32) -> Request? {
        var bytes = Data()
        var buffer = [UInt8](repeating: 0, count: 4_096)
        let end = Data("\r\n\r\n".utf8)

        while true {
            if let head = bytes.range(of: end) {
                let lines = String(decoding: bytes[..<head.lowerBound], as: UTF8.self).components(separatedBy: "\r\n")
                let headers = Dictionary(lines.dropFirst().map { line in
                    let colon = line.firstIndex(of: ":") ?? line.endIndex

                    return (line[..<colon].lowercased(), line[colon...].dropFirst().trimmingCharacters(in: .whitespaces))
                }) { first, _ in first }
                let body = bytes[head.upperBound...]

                if body.count >= Int(headers["content-length"] ?? "") ?? 0 {
                    return Request(line: lines[0], headers: headers, body: Data(body))
                }
            }

            let count = Platform.read(connection, &buffer, buffer.count)

            guard count > 0 else {
                return nil
            }

            bytes.append(contentsOf: buffer[..<count])
        }
    }

    @discardableResult
    private static func write(_ text: String, to connection: Int32) -> Bool {
        var bytes = Array(text.utf8)[...]

        while !bytes.isEmpty {
            let count = bytes.withUnsafeBytes { Platform.write(connection, $0.baseAddress, $0.count) }

            guard count > 0 else {
                return false
            }

            bytes = bytes.dropFirst(count)
        }

        return true
    }
}
