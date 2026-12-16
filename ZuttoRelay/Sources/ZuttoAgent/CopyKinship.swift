//
//  CopyKinship.swift
//  Zutto Agent
//

import ZuttoRelay

/// The kinship of Zutto Agent's holders on a Mac: the agent runs from a copy of its
/// bundle the app made, `<copies>/<build>/Zutto Agent.app`, and a holder is its own
/// when it runs the same program, and another copy's when it runs the program of a
/// copy beside it. The agent inside an app is no copy.
nonisolated struct CopyKinship: HolderKinship {
    /// The agent's program, every link followed.
    let executable: String

    func isOwn(_ holder: HolderProcess) -> Bool {
        holder.executable == executable || ProgramProcesses.resolved(holder.executable) == executable
    }

    func copy(of holder: HolderProcess) -> String? {
        Self.copy(of: ProgramProcesses.resolved(holder.executable), besideCopyOf: executable)
    }

    /// The build of the copy a program is the agent of, when it is a copy beside
    /// the one of a program: `<copies>/<build>/Zutto Agent.app/Contents/MacOS/Zutto Agent`,
    /// with the same `<copies>` and the same path inside the copy. Both paths are as
    /// the system has the files, every link followed.
    static func copy(of program: String, besideCopyOf own: String) -> String? {
        let inCopy = 1 + DaemonProgram.executableInBundle.split(separator: "/").count
        let ownParts = own.split(separator: "/", omittingEmptySubsequences: false)
        let parts = program.split(separator: "/", omittingEmptySubsequences: false)

        guard parts.count == ownParts.count, ownParts.count > inCopy + 2 else {
            return nil
        }

        let copies = ownParts.count - inCopy - 1
        let build = parts[copies]

        guard parts[..<copies] == ownParts[..<copies], parts[(copies + 1)...] == ownParts[(copies + 1)...] else {
            return nil
        }

        return build.isEmpty || build == "." || build == ".." ? nil : String(build)
    }
}
