//
//  HostPlace.swift
//  ZuttoEngine
//

internal import Foundation

/// Where an SSH server is: a host and a port. A host is one place however it was
/// typed: its capitals do not count, nor the dot a full name may end with, and an
/// IPv6 address is taken in its one short form.
nonisolated struct HostPlace: Hashable, Sendable {
    let host: String
    let port: Int

    init(host: String, port: Int) {
        let host = host.lowercased()

        if let address = Self.address(host) {
            self.host = address
        } else if host.hasSuffix(".") {
            self.host = String(host.dropLast())
        } else {
            self.host = host
        }

        self.port = port
    }

    /// An IPv6 address in its short form, with its zone if it names one; `nil` for a
    /// text that is no IPv6 address.
    static func address(_ text: String) -> String? {
        let parts = text.split(separator: "%", maxSplits: 1, omittingEmptySubsequences: false)
        var address = in6_addr()

        guard let first = parts.first, inet_pton(AF_INET6, String(first), &address) == 1 else {
            return nil
        }

        var written = [CChar](repeating: 0, count: Int(INET6_ADDRSTRLEN))

        guard inet_ntop(AF_INET6, &address, &written, socklen_t(written.count)) != nil else {
            return nil
        }

        let short = written.withUnsafeBufferPointer { String(cString: $0.baseAddress!) }

        return parts.count == 2 ? short + "%" + parts[1] : short
    }
}
