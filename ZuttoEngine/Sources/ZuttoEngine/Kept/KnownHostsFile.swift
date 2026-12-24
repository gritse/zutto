//
//  KnownHostsFile.swift
//  ZuttoEngine
//

internal import ZuttoSSH

/// `known-hosts.json`: the host keys the person trusted, each whole, by host and port.
///
///     {"format":1,"hosts":[{"host":"workshop.example","key":"ssh-ed25519 AAAA…","port":22}]}
nonisolated struct KnownHostsFile: Codable, Equatable, Sendable {
    var format = KeptFormat.current
    var hosts: [Entry]

    struct Entry: Codable, Equatable, Sendable {
        var host: String
        var port: Int
        var key: String
    }

    init(_ hosts: [KnownHost]) {
        self.hosts = hosts.map { Entry(host: $0.host, port: $0.port, key: $0.key) }
    }

    /// The host keys it lists; `nil` when an entry is none this app can have written:
    /// a key that cannot be read, or a second one for a place.
    var known: [KnownHost]? {
        var known: [KnownHost] = []

        for entry in hosts {
            let host = KnownHost(host: entry.host, port: entry.port, key: entry.key)

            guard SSHHostKey(line: entry.key)?.line == entry.key, !known.contains(where: { $0.place == host.place }) else {
                return nil
            }

            known.append(host)
        }

        return known
    }
}
