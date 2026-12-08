//
//  CatalogLimits.swift
//  Hangar
//

/// How much a Hangar may put into the catalog, so that the whole of it, as a
/// snapshot or the answer to `list`, always fits a line on the agent's socket
/// (`DaemonLineReader.longLength`, 1 MiB): with every field at its longest, the
/// workspaces come to about 120 KiB and the sessions to about 600 KiB. A request
/// over a limit does not fit the catalog, and is answered with 65.
///
/// What the agent writes itself, a session's Claude Code session, keeps to the
/// limits of text too.
public nonisolated enum CatalogLimits {
    /// The most bytes a name, a symbol or a colour has.
    public static let textBytes = 256

    /// The most bytes a directory has, the system's own limit of a path.
    public static let directoryBytes = 1024

    /// The most workspaces a catalog has.
    public static let workspaces = 128

    /// The most sessions a catalog has.
    public static let sessions = 256

    /// What is too long in a request, in words, or `nil` when nothing is.
    static func overLong(_ request: CatalogRequest) -> String? {
        let texts = [("name", request.name), ("icon", request.icon), ("color", request.color)]

        for (field, text) in texts where (text?.utf8.count ?? 0) > textBytes {
            return "a \(field) has at most \(textBytes) bytes"
        }

        guard (request.directory?.utf8.count ?? 0) <= directoryBytes else {
            return "a directory has at most \(directoryBytes) bytes"
        }

        return nil
    }
}
