//
//  ClaudeCodeProgram+Running.swift
//  Hangar
//

import Foundation

// The sessions `claude agents --json` lists as running in a terminal, read for an
// import: Hangar Agent answers `claude_sessions` with them (`CatalogClaudeSession`).

nonisolated extension ClaudeCodeProgram {
    /// Every session that runs in a terminal, as the listing has it, in its order, or
    /// `nil` when it cannot be read. A session in the background, or one that has no
    /// id, process or directory yet, is left out.
    public static func running(in output: Data) -> [CatalogClaudeSession]? {
        guard let entries = try? JSONDecoder().decode([Running].self, from: output) else {
            return nil
        }

        return entries.compactMap { entry in
            guard entry.kind == "interactive", let id = entry.sessionId, let pid = entry.pid, let directory = entry.cwd else {
                return nil
            }

            return CatalogClaudeSession(
                id: id,
                name: entry.name,
                directory: directory,
                state: entry.status,
                startedAt: entry.startedAt.flatMap { Int(exactly: $0.rounded()) },
                pid: pid
            )
        }
    }

    /// A session as the import reads it, each field on its own.
    private struct Running: Decodable {
        let pid: Int32?
        let sessionId: String?
        let cwd: String?
        let kind: String?
        let name: String?
        let status: String?
        let startedAt: Double?

        private enum CodingKeys: String, CodingKey {
            case pid, sessionId, cwd, kind, name, status, startedAt
        }

        init(from decoder: any Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)

            pid = try? values.decode(Int32.self, forKey: .pid)
            sessionId = try? values.decode(String.self, forKey: .sessionId)
            cwd = try? values.decode(String.self, forKey: .cwd)
            kind = try? values.decode(String.self, forKey: .kind)
            name = try? values.decode(String.self, forKey: .name)
            status = try? values.decode(String.self, forKey: .status)
            startedAt = try? values.decode(Double.self, forKey: .startedAt)
        }
    }
}
