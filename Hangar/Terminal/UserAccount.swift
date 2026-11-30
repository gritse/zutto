//
//  UserAccount.swift
//  Hangar
//

import Foundation

/// What the system's account entry says about the person the app runs as.
nonisolated struct UserAccount: Equatable, Sendable {
    /// The login name.
    var name: String

    /// The home folder.
    var home: String

    /// The shell the account logs in with.
    var shell: String

    /// The entry of the user the app runs as. Without one, the name and the home folder
    /// are the ones Foundation knows, and the shell is zsh, the shell of a new Mac account.
    static var current: UserAccount {
        guard let entry = getpwuid(getuid())?.pointee else {
            return UserAccount(name: NSUserName(), home: NSHomeDirectory(), shell: "/bin/zsh")
        }

        return UserAccount(
            name: String(cString: entry.pw_name),
            home: String(cString: entry.pw_dir),
            shell: String(cString: entry.pw_shell)
        )
    }
}
