//
//  TestWebServer.swift
//  ZuttoEngineLiveTests
//

#if os(macOS)
import Foundation
import Synchronization

/// A web server of a test's own, on a free port of 127.0.0.1 and over plain HTTP: it notes
/// what it is asked and answers as the test says. Each connection is answered once and closed.
/// What the system adds to a request, keeps of an answer or does by itself only shows here:
/// a network that is played under `URLSession` has none of it.
nonisolated final class TestWebServer: Sendable {
    struct Answer: Sendable {
        var status: Int
        var headers: [String: String] = [:]
        var body = ""
    }

    struct Request: Sendable {
        /// As `PUT /v1/devices/7C9E… HTTP/1.1`.
        let line: String

        /// By their names in small letters.
        let headers: [String: String]
    }

    private let listening: Int32
    private let port: UInt16
    private let answer: Answer
    private let seen = Mutex<[Request]>([])
    private let isClosed = Mutex(false)

    /// Says that nobody listens any more.
    private let ended = DispatchSemaphore(value: 0)

    init(_ answer: Answer) throws {
        self.answer = answer

        let descriptor = socket(AF_INET, SOCK_STREAM, 0)
        var address = Self.address(port: 0)
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)

        let listens = withUnsafeMutablePointer(to: &address) { address in
            address.withMemoryRebound(to: sockaddr.self, capacity: 1) { address in
                bind(descriptor, address, length) == 0 && listen(descriptor, 16) == 0 && getsockname(descriptor, address, &length) == 0
            }
        }

        guard listens else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }

        listening = descriptor
        port = UInt16(bigEndian: address.sin_port)

        Thread.detachNewThread { [self] in
            serve()
        }
    }

    private func serve() {
        while true {
            let connection = accept(listening, nil, nil)

            guard !isClosed.withLock({ $0 }) else {
                Darwin.close(connection)
                Darwin.close(listening)
                ended.signal()

                return
            }

            if let request = Self.read(connection) {
                seen.withLock { $0.append(request) }
                Self.write(answer, to: connection)
            }

            Darwin.close(connection)
        }
    }

    /// Ends it, and returns once a connection is refused. The thread that accepts closes the
    /// socket itself, and is woken for it by one connection more.
    func close() {
        isClosed.withLock { $0 = true }

        let last = socket(AF_INET, SOCK_STREAM, 0)
        var address = Self.address(port: port)

        _ = withUnsafePointer(to: &address) { address in
            address.withMemoryRebound(to: sockaddr.self, capacity: 1) { address in
                connect(last, address, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }

        ended.wait()
        Darwin.close(last)
    }

    private static func address(port: UInt16) -> sockaddr_in {
        var address = sockaddr_in()

        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = port.bigEndian
        address.sin_addr.s_addr = UInt32(0x7F00_0001).bigEndian

        return address
    }

    var root: URL {
        URL(string: "http://127.0.0.1:\(port)")!
    }

    /// What it was asked, in order.
    var requests: [Request] {
        seen.withLock { $0 }
    }

    private static func read(_ connection: Int32) -> Request? {
        var bytes = Data()
        var buffer = [UInt8](repeating: 0, count: 4_096)

        while true {
            if let head = bytes.range(of: Data("\r\n\r\n".utf8)) {
                let lines = String(decoding: bytes[..<head.lowerBound], as: UTF8.self).components(separatedBy: "\r\n")
                var headers: [String: String] = [:]

                for line in lines.dropFirst() {
                    let parts = line.split(separator: ":", maxSplits: 1)

                    if parts.count == 2 {
                        headers[parts[0].lowercased()] = parts[1].trimmingCharacters(in: .whitespaces)
                    }
                }

                if bytes.distance(from: head.upperBound, to: bytes.endIndex) >= Int(headers["content-length"] ?? "") ?? 0 {
                    return Request(line: lines[0], headers: headers)
                }
            }

            let count = Darwin.read(connection, &buffer, buffer.count)

            guard count > 0 else {
                return nil
            }

            bytes.append(contentsOf: buffer[..<count])
        }
    }

    private static func write(_ answer: Answer, to connection: Int32) {
        let headers = answer.headers.map { "\($0.key): \($0.value)\r\n" }.joined()
        let text = "HTTP/1.1 \(answer.status) Said\r\n\(headers)Content-Length: \(answer.body.utf8.count)\r\nConnection: close\r\n\r\n\(answer.body)"

        _ = Array(text.utf8).withUnsafeBytes { Darwin.write(connection, $0.baseAddress, $0.count) }
    }
}
#endif
