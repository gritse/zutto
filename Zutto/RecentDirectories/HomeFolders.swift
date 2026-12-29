//
//  HomeFolders.swift
//  Zutto
//

/// Tells whether a directory is the home folder of the machine it is on, which the
/// recent directories leave out: a new workspace starts there anyway.
///
/// This Mac's is known. No agent tells its machine's, so there the usual places decide:
/// a home in another one, such as `/data/home/me`, is a directory like any other.
nonisolated enum HomeFolders {
    /// The home folders of the system's administrator, on Linux and on a Mac.
    private static let administrators: Set<String> = ["/root", "/var/root", "/private/var/root"]

    /// The folders that hold the home folder of each person.
    private static let parents: Set<String> = ["/home", "/var/home", "/Users"]

    /// - Parameter thisMacs: This Mac's home folder, with its links followed.
    static func isHome(_ directory: RecentDirectory, thisMacs: String?) -> Bool {
        guard directory.machine != nil else {
            return directory.path == thisMacs
        }

        if administrators.contains(directory.path) {
            return true
        }

        guard let slash = directory.path.lastIndex(of: "/"), directory.path[slash...].count > 1 else {
            return false
        }

        return parents.contains(String(directory.path[..<slash]))
    }
}
