//
//  MachinesFile.swift
//  ZuttoEngine
//

internal import Foundation

/// `machines.json`: the machines, in the order they were added.
///
///     {"format":1,"machines":[{"host":"workshop.example","id":"5B1D…","kind":"linux","name":"Workshop","port":22,"user":"me"}]}
nonisolated struct MachinesFile: Codable, Equatable, Sendable {
    var format = KeptFormat.current
    var machines: [Entry]

    struct Entry: Codable, Equatable, Sendable {
        var id: String
        var name: String
        var host: String
        var port: Int
        var user: String
        var kind: String
    }

    init(_ records: [MachineRecord]) {
        machines = records.map { record in
            Entry(id: record.id.rawValue, name: record.name, host: record.host, port: record.port, user: record.user, kind: Self.word(for: record.system))
        }
    }

    /// What a machine's system is called in the file, for good.
    private static func word(for system: MachineSystem) -> String {
        switch system {
        case .linux: "linux"
        case .mac: "mac"
        }
    }

    /// The machines it lists; `nil` when an entry is none this app can have written: an
    /// id that is no UUID or is there twice, a port that is none, a system it does not
    /// know.
    var records: [MachineRecord]? {
        var records: [MachineRecord] = []

        for entry in machines {
            guard UUID(uuidString: entry.id) != nil,
                  !records.contains(where: { $0.id.rawValue == entry.id }),
                  (1...65535).contains(entry.port),
                  let system = MachineSystem.allCases.first(where: { Self.word(for: $0) == entry.kind }) else {
                return nil
            }

            records.append(MachineRecord(
                id: Machine.ID(rawValue: entry.id),
                name: entry.name,
                host: entry.host,
                port: entry.port,
                user: entry.user,
                system: system
            ))
        }

        return records
    }
}
