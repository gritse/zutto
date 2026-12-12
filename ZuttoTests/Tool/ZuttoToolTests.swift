//
//  ZuttoToolTests.swift
//  ZuttoTests
//

import Foundation
import Synchronization
import Testing
@testable import Zutto
@testable import ZuttoRelayTestSupport

/// What `zutto` answers, with its config in a folder of the test's (`ZUTTO_HOME`).
@MainActor
final class ZuttoToolTests {
    private let folder: TemporaryFolder

    init() throws {
        folder = try TemporaryFolder()
    }

    private var config: URL { folder.url.appending(path: "config") }

    private func context(reloads: Bool = true, asked: (@Sendable (String) -> Void)? = nil) -> ToolContext {
        ToolContext(
            environment: [StorageLocations.homeVariable: folder.url.path],
            bundledThemes: nil,
            version: "0.7",
            reload: { path in
                asked?(path)

                return reloads
            }
        )
    }

    private func answer(_ arguments: String..., reloads: Bool = true) -> ToolAnswer {
        ZuttoTool.answer(to: arguments, in: context(reloads: reloads))
    }

    @Test func helpNamesEveryCommandAndTheSteps() {
        let help = answer("--help")

        #expect(help.status == ToolAnswer.success)

        for word in ["config --help", "config reference", "config path", "config themes", "config check", "config backup", "reload"] {
            #expect(help.output.contains("zutto " + word), "\(word)")
        }
    }

    @Test func configHelpSaysThePathTheMarkerAndEverySetting() {
        let help = answer("config", "--help")

        #expect(help.output.contains(config.path))
        #expect(help.output.contains(ConfigReference.marker))

        for setting in ConfigSetting.all {
            #expect(help.output.contains("\n\(setting.key) = "), "\(setting.key)")
        }
    }

    @Test func pathIsTheConfigInZuttoHome() {
        #expect(answer("config", "path") == ToolAnswer(output: config.path + "\n"))
        #expect(!FileManager.default.fileExists(atPath: config.path))
    }

    @Test func referenceOfAnUnknownKeyFails() {
        let reference = answer("config", "reference", "font-size", "font-sise")

        #expect(reference.output.hasPrefix("font-size = "))
        #expect(reference.error == "zutto: no such setting: font-sise\n")
        #expect(reference.status == ToolAnswer.failure)
    }

    @Test func checkSaysOKOrNamesEachProblem() throws {
        #expect(answer("config", "check").status == ToolAnswer.success)

        try "font-size = 14\ntheme = \n".write(to: config, atomically: true, encoding: .utf8)
        #expect(answer("config", "check") == ToolAnswer(output: "OK: 2 settings set\n"))

        try "font-size = 14\nfont-sise = 12\nfont-size = abc\n".write(to: config, atomically: true, encoding: .utf8)
        let check = answer("config", "check")

        #expect(check.output == "line 2: font-sise: no such setting\nline 3: font-size = abc: takes a number, 1 or more\n")
        #expect(check.status == ToolAnswer.failure)
    }

    /// A file that was named has to be there, and be a file; the config that is not
    /// there yet is all defaults.
    @Test func checkOfANamedFileThatIsNotThereOrAFolderFails() throws {
        let missing = answer("config", "check", folder.url.appending(path: "nope").path)

        #expect(missing.status == ToolAnswer.failure)
        #expect(missing.error.hasPrefix("zutto: no such file: "))

        let directory = answer("config", "check", folder.url.path)

        #expect(directory.status == ToolAnswer.failure)
        #expect(directory.error.hasSuffix(" is a directory\n"))
    }

    @Test func checkFindsTheOwnThemes() throws {
        try FileManager.default.createDirectory(at: folder.url.appending(path: "themes"), withIntermediateDirectories: true)
        try "".write(to: folder.url.appending(path: "themes/Mine"), atomically: true, encoding: .utf8)
        try "theme = Mine\n".write(to: config, atomically: true, encoding: .utf8)

        #expect(answer("config", "check").status == ToolAnswer.success)
        #expect(answer("config", "themes", "MIN") == ToolAnswer(output: "Mine\n"))
    }

    @Test func backupCopiesTheConfigBesideIt() throws {
        #expect(answer("config", "backup").status == ToolAnswer.failure)

        try "font-size = 14\n".write(to: config, atomically: true, encoding: .utf8)
        let backup = folder.url.appending(path: "config.bak")

        #expect(answer("config", "backup") == ToolAnswer(output: backup.path + "\n"))
        #expect(try String(contentsOf: backup, encoding: .utf8) == "font-size = 14\n")
    }

    @Test func reloadAsksForTheFolderWithItsLinksFollowed() {
        let asked = Mutex<[String]>([])
        let reloaded = ZuttoTool.answer(to: ["reload"], in: context { path in asked.withLock { $0.append(path) } })

        #expect(reloaded == ToolAnswer(output: "Reloaded.\n"))
        #expect(asked.withLock { $0 } == [ConfigReloadSignal.key(of: folder.url)])

        let unanswered = answer("reload", reloads: false)

        #expect(unanswered.status == ToolAnswer.nobodyAnswered)
        #expect(unanswered.output.hasPrefix("No running Zutto reads "))
    }

    @Test func usageErrorGoesToStandardErrorWithStatus2() {
        let refused = answer("config", "set", "font-size", "15")

        #expect(refused.output.isEmpty)
        #expect(refused.error.hasPrefix("zutto: no such config command: set\n"))
        #expect(refused.status == ToolAnswer.usage)
    }

    @Test func toolFindsItsAppThroughTheLink() throws {
        let helpers = folder.url.appending(path: "Zutto.app/Contents/Helpers")

        try FileManager.default.createDirectory(at: helpers, withIntermediateDirectories: true)
        try "".write(to: helpers.appending(path: "zutto"), atomically: true, encoding: .utf8)
        try FileManager.default.createSymbolicLink(atPath: folder.url.appending(path: "zutto").path, withDestinationPath: helpers.appending(path: "zutto").path)

        let app = ToolBundle(executable: folder.url.appending(path: "zutto").path)

        #expect(app?.contents.lastPathComponent == "Contents")
        #expect(ToolBundle(executable: folder.url.appending(path: "elsewhere/zutto").path) == nil)
    }

    /// The tests run in the built app, which carries the tool beside its agent.
    @Test func appCarriesTheTool() {
        let tool = Bundle.main.bundleURL.appending(path: "Contents/Helpers/zutto")

        #expect(FileManager.default.isExecutableFile(atPath: tool.path))
    }
}
