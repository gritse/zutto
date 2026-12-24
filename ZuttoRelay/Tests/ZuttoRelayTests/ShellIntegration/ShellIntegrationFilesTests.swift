//
//  ShellIntegrationFilesTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The scripts as files: where they are written, and when.
struct ShellIntegrationFilesTests {
    private static func permissions(of path: String) throws -> Int? {
        try FileManager.default.attributesOfItem(atPath: path)[.posixPermissions] as? Int
    }

    private static func text(of path: String) -> String? {
        FileManager.default.contents(atPath: path).map { String(decoding: $0, as: UTF8.self) }
    }

    /// In a folder whose path has a space, as Application Support has.
    @Test func scriptsAreWrittenIntoAFolderNamedByTheirFingerprintThatIsTheUsersAlone() throws {
        let folder = try TemporaryFolder()
        let place = folder.url.path + "/Application Support/shell-integration"
        let scripts = try #require(ShellIntegration.write(under: place))

        #expect(scripts == place + "/" + ShellIntegration.fingerprint)
        #expect(ShellIntegration.fingerprint.count == 16)
        #expect(Self.text(of: scripts + "/zsh/.zshenv") == ShellIntegration.zshScript)
        #expect(Self.text(of: scripts + "/bash/zutto.bash") == ShellIntegration.bashScript)

        for made in [place, scripts, scripts + "/zsh", scripts + "/bash"] {
            #expect(try Self.permissions(of: made) == 0o700)
        }

        for file in [scripts + "/zsh/.zshenv", scripts + "/bash/zutto.bash"] {
            #expect(try Self.permissions(of: file) == 0o600)
        }
    }

    @Test func scriptsThatAreThereAreNotWrittenAgain() throws {
        let folder = try TemporaryFolder()
        let scripts = try #require(ShellIntegration.write(under: folder.url.path))
        let file = scripts + "/zsh/.zshenv"
        let long = Date(timeIntervalSince1970: 1_000_000)

        try FileManager.default.setAttributes([.modificationDate: long], ofItemAtPath: file)

        #expect(ShellIntegration.write(under: folder.url.path) == scripts)
        #expect(try FileManager.default.attributesOfItem(atPath: file)[.modificationDate] as? Date == long)
    }

    @Test func scriptThatSaysSomethingElseIsWrittenAnew() throws {
        let folder = try TemporaryFolder()
        let scripts = try #require(ShellIntegration.write(under: folder.url.path))
        let file = scripts + "/bash/zutto.bash"

        try Data("echo edited\n".utf8).write(to: URL(fileURLWithPath: file))

        #expect(ShellIntegration.write(under: folder.url.path) == scripts)
        #expect(Self.text(of: file) == ShellIntegration.bashScript)
        #expect(try FileManager.default.contentsOfDirectory(atPath: scripts + "/bash") == ["zutto.bash"])
    }

    /// The shell is then started without the scripts.
    @Test func folderThatCannotBeWrittenIntoGivesNone() throws {
        let folder = try TemporaryFolder()
        let file = folder.url.path + "/a file"

        try Data().write(to: URL(fileURLWithPath: file))

        #expect(ShellIntegration.write(under: file) == nil)
        #expect(ShellIntegration.write(under: file + "/below") == nil)
    }

    // MARK: Whether a shell can be handed its script

    /// zsh reads the system's own startup file before ours, with our folder in
    /// `ZDOTDIR`: one that says anything of `ZDOTDIR` would go by ours.
    @Test(arguments: [
        ": ${ZDOTDIR:=$HOME/.config/zsh}\n",
        "# The folder\n  export ZDOTDIR=\"$HOME/.zsh\"\n",
        "export PATH=/usr/local/bin:$PATH # ZDOTDIR is left to the person\n",
    ])
    func zshIsNotHandedItsScriptWhereTheSystemsFileNamesItsFolder(text: String) throws {
        let folder = try TemporaryFolder()
        let file = folder.url.path + "/zshenv"

        try Data(text.utf8).write(to: URL(fileURLWithPath: file))

        #expect(!ShellIntegration.suits(.zsh, systemFiles: [folder.url.path + "/none", file]))
        #expect(ShellIntegration.suits(.bash, systemFiles: [file]))
    }

    @Test func zshIsHandedItsScriptWhereTheSystemsFileSaysNothingOfItsFolder() throws {
        let folder = try TemporaryFolder()
        let file = folder.url.path + "/zshenv"

        try Data("# ZDOTDIR is left to the person\n\t # : ${ZDOTDIR:=x}\nexport PATH=/usr/local/bin:$PATH\n".utf8).write(to: URL(fileURLWithPath: file))

        #expect(ShellIntegration.suits(.zsh, systemFiles: [file]))
        #expect(ShellIntegration.suits(.zsh, systemFiles: [folder.url.path + "/none"]))
        #expect(ShellIntegration.suits(.zsh, systemFiles: []))
    }

    /// The scripts end with a line end, and have no tab, which no editor shows.
    @Test func scriptsAreWholeLines() {
        for shell in IntegratedShell.allCases {
            let script = ShellIntegration.script(of: shell)

            #expect(script.hasSuffix("\n"))
            #expect(!script.hasSuffix("\n\n"))
            #expect(!script.contains("\t"))
        }
    }

    /// A script kept as a text in a Swift file is not the script any more once one
    /// backslash of it is read as Swift's. The numbers are FNV-1a of the scripts as
    /// they were checked, as files, worked out apart from this code: they change with
    /// every change to a script, on purpose. The pieces are the kinds of text a
    /// string in Swift would have changed.
    @Test func scriptsAreToTheLetterTheTextsThatWereChecked() throws {
        #expect(ShellIntegration.checksum(of: ShellIntegration.bashScript) == 0x061E_B973_7877_1C21)
        #expect(ShellIntegration.checksum(of: ShellIntegration.zshScript) == 0x1CFF_CBBB_AD68_53D2)

        let pieces: [IntegratedShell: [String]] = [
            .bash: [
                #"$'\e]2;\a'"#,
                #"'\e]2;%s\a'"#,
                #"printf '\e]98886\a%s' "${__zutto[1]}""#,
                #"$'\xC2'[$'\x80'-$'\x9F']"#,
                #"$'\1\2\3\4\5\6\7\10\13"#,
                #"[!\ -~]"#,
                #"%%$'\n'*"#,
                #""${__zutto[4]-(exit \$?)}""#,
                #"(__zutto[7]=${__zutto[6]-0})"#,
                "PROMPT_COMMAND %s \\\n    \"${__zutto[2]}",
            ],
            .zsh: [
                #"print -n "\e]98886\a\e]2;\a""#,
                #"printf "\e]2;%s\a""#,
                #"\builtin \unset "ZDOTDIR""#,
                #"LC_ALL=C.UTF-8 letter="é""#,
            ],
        ]

        let folder = try TemporaryFolder()
        let scripts = try #require(ShellIntegration.write(under: folder.url.path))

        // The signal's number is written out in both scripts: it is the one the
        // session's terminal takes.
        #expect(PromptSignal.bytes == Array("\u{1B}]98886\u{07}".utf8))

        for shell in IntegratedShell.allCases {
            let script = ShellIntegration.script(of: shell)

            for piece in pieces[shell, default: []] {
                #expect(script.contains(piece), "\(piece)")
            }

            #expect(FileManager.default.contents(atPath: ShellIntegration.file(of: shell, in: scripts)) == Data(script.utf8))
        }
    }
}
