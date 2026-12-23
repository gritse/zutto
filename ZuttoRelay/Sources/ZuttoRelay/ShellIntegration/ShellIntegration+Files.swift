//
//  ShellIntegration+Files.swift
//  Zutto
//

import Foundation

// The scripts as files, which a shell reads while it starts and never again.

nonisolated extension ShellIntegration {
    /// The name of the folder the scripts are written into: a fingerprint of their
    /// texts, so that the scripts on disk are always this program's, and two versions
    /// of it never share a folder. A shell from before an update keeps what it read.
    static let fingerprint: String = {
        let hash = String(checksum(of: zshScript + "\u{0}" + bashScript), radix: 16)

        return String(repeating: "0", count: max(0, 16 - hash.count)) + hash
    }()

    /// FNV-1a, 64 bits, over a text's UTF-8 bytes: enough to tell one text of a script
    /// from another, which is all it is for.
    static func checksum(of text: String) -> UInt64 {
        var hash: UInt64 = 0xCBF2_9CE4_8422_2325

        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash &*= 0x0000_0100_0000_01B3
        }

        return hash
    }

    /// The folder of a shell's script in the scripts' folder, which for zsh is the
    /// folder `ZDOTDIR` names.
    static func folder(of shell: IntegratedShell, in scripts: String) -> String {
        scripts + "/" + shell.rawValue
    }

    /// A shell's script in the scripts' folder: zsh's is named as the startup file it
    /// is read in place of.
    static func file(of shell: IntegratedShell, in scripts: String) -> String {
        switch shell {
        case .zsh: folder(of: shell, in: scripts) + "/.zshenv"
        case .bash: folder(of: shell, in: scripts) + "/zutto.bash"
        }
    }

    /// The text of a shell's script.
    static func script(of shell: IntegratedShell) -> String {
        switch shell {
        case .zsh: zshScript
        case .bash: bashScript
        }
    }

    /// Whether a shell on this machine can be handed its script. zsh cannot where the
    /// system's own startup file, which zsh reads first, says anything of `ZDOTDIR`:
    /// it would see our folder there in place of the person's or of none, and what it
    /// then does, as keeping a folder that is set and naming one that is not, cannot
    /// be put right afterwards. A line that is a comment says nothing; any other
    /// mention counts, whatever the line does with it.
    ///
    /// - Parameter systemFiles: The files to look in. A test says them.
    static func suits(_ shell: IntegratedShell, systemFiles: [String] = systemZshFiles) -> Bool {
        guard shell == .zsh else {
            return true
        }

        return !systemFiles.contains { file in
            guard let text = FileManager.default.contents(atPath: file) else {
                return false
            }

            return String(decoding: text, as: UTF8.self).split(whereSeparator: \.isNewline).contains { line in
                let line = line.drop { $0 == " " || $0 == "\t" }

                return !line.hasPrefix("#") && line.contains("ZDOTDIR")
            }
        }
    }

    /// The scripts' folder for a program that is about to be started, written under
    /// `folder`, or `nil` when the program is started as it is: it is no shell that
    /// has a script, it cannot be handed one on this machine (`suits`), or the scripts
    /// could not be written.
    public static func scripts(forShellAt executable: String, under folder: String) -> String? {
        guard let shell = IntegratedShell(executable: executable), suits(shell) else {
            return nil
        }

        return write(under: folder)
    }

    /// Writes the scripts where they are not there yet, or say something else, in a
    /// folder of their own under `folder`, the user's alone. A file is replaced whole,
    /// so that a shell that starts meanwhile reads the old one or the new one.
    ///
    /// The folders of other fingerprints are left where they are. A shell reads its
    /// file a moment after whoever starts it wrote it, and a holder of another copy
    /// of the program may be starting one right now: whatever takes old folders away
    /// one day must never take one that a shell being started is about to read.
    ///
    /// - Returns: The scripts' folder, for `add(_:for:to:)`, or `nil` when a script
    ///   could not be written: the shell is then started without them.
    static func write(under folder: String) -> String? {
        let scripts = folder + "/" + fingerprint

        do {
            for shell in IntegratedShell.allCases {
                try write(script(of: shell), to: file(of: shell, in: scripts), in: self.folder(of: shell, in: scripts))
            }
        } catch {
            return nil
        }

        return scripts
    }

    private static func write(_ text: String, to file: String, in folder: String) throws {
        let files = FileManager.default
        let text = Data(text.utf8)

        try files.createDirectory(
            atPath: folder,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )

        guard files.contents(atPath: file) != text else {
            return
        }

        try text.write(to: URL(fileURLWithPath: file), options: .atomic)
        try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file)
    }
}
