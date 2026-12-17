//
//  HostMachine+ThisOne.swift
//  Zutto
//

import Foundation

// What the machine a session's process runs on is, read from the system: here, where
// the session side is a process, and not where its shell is chosen (`HostShell`).

nonisolated extension HostMachine {
    /// The machine this process runs on, as it is now.
    static var thisOne: HostMachine {
        HostMachine(environment: ProcessInfo.processInfo.environment, account: .current) { path in
            var isFolder: ObjCBool = false

            guard FileManager.default.fileExists(atPath: path, isDirectory: &isFolder), !isFolder.boolValue else {
                return false
            }

            return FileManager.default.isExecutableFile(atPath: path)
        }
    }
}

nonisolated extension HostAccount {
    /// How many bytes the system's entry of an account is given room for, texts
    /// included. Entries are a few hundred bytes long.
    private static let entrySize = 16 << 10

    /// The entry of the user this process runs as, or `nil` when the machine's list
    /// of accounts has none, or one without a name, a home folder or a shell.
    ///
    /// The system writes the entry's texts into room it is handed, and the entry
    /// points into that room: so the texts are copied out while the room is held.
    public static var current: HostAccount? {
        var entry = passwd()
        var found: UnsafeMutablePointer<passwd>?
        var texts = [CChar](repeating: 0, count: entrySize)

        return texts.withUnsafeMutableBufferPointer { room -> HostAccount? in
            guard getpwuid_r(getuid(), &entry, room.baseAddress, room.count, &found) == 0, found != nil else {
                return nil
            }

            guard let name = entry.pw_name, let home = entry.pw_dir, let shell = entry.pw_shell else {
                return nil
            }

            return HostAccount(name: String(cString: name), home: String(cString: home), shell: String(cString: shell))
        }
    }
}
