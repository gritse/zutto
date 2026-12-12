//
//  ZuttoTool.swift
//  Zutto
//

import Foundation

/// `zutto`, the command-line tool that comes with Zutto: it explains the config, checks
/// it with the rules the app reads it by, backs it up and asks the running app to read
/// it again. It knows the settings of the app it came with, from the same table
/// (`ConfigSetting.all`). Claude Code's skill for Zutto works through it.
///
/// Everything it says is English and plain text, outside the string catalog, as the
/// settings reference is: a program reads it as often as a person does.
nonisolated enum ZuttoTool {
    /// The answer to the arguments that follow the tool's name.
    static func answer(to arguments: [String], in context: ToolContext) -> ToolAnswer {
        do throws(ToolUsageError) {
            return run(try ToolCommand(arguments: arguments), in: context)
        } catch {
            return .failed(error.message + "\n" + "Run \"zutto --help\" for the commands.", status: ToolAnswer.usage)
        }
    }

    static func run(_ command: ToolCommand, in context: ToolContext) -> ToolAnswer {
        let folder = ConfigFolder(url: context.locations.configDirectory)

        switch command {
        case .help:
            return ToolAnswer(output: ToolTexts.help)

        case .version:
            return .lines(["zutto " + (context.version ?? "(not inside Zutto.app)")])

        case .configHelp:
            return ToolAnswer(output: ToolTexts.configHelp(folder: folder))

        case .reference(let keys):
            return reference(keys)

        case .path:
            return .lines([folder.config.path])

        case .themes(let text):
            return themes(matching: text, in: context)

        case .check(let file):
            return check(file.map { URL(filePath: $0) } ?? folder.config, isNamed: file != nil, in: context)

        case .backup:
            return backup(folder)

        case .reload:
            return reload(folder, in: context)
        }
    }

    private static func reference(_ keys: [String]) -> ToolAnswer {
        guard !keys.isEmpty else {
            return ToolAnswer(output: ConfigReference.plain(ConfigSetting.all))
        }

        let settings = keys.compactMap(ConfigSetting.named)
        let unknown = keys.filter { ConfigSetting.named($0) == nil }

        var answer = ToolAnswer(output: ConfigReference.plain(settings))

        if !unknown.isEmpty {
            answer.error = unknown.map { "zutto: no such setting: \($0)\n" }.joined()
            answer.status = ToolAnswer.failure
        }

        return answer
    }

    private static func themes(matching text: String?, in context: ToolContext) -> ToolAnswer {
        let names = themes(in: context).names

        guard let text, !text.isEmpty else {
            return .lines(names)
        }

        return .lines(names.filter { $0.localizedCaseInsensitiveContains(text) })
    }

    private static func themes(in context: ToolContext) -> ConfigThemes {
        ConfigThemes(own: ConfigFolder(url: context.locations.configDirectory).themes, bundled: context.bundledThemes)
    }

    /// - Parameter isNamed: Whether the file was named: a missing one is a mistake
    ///   then, and the config that is not there yet is all defaults.
    private static func check(_ file: URL, isNamed: Bool, in context: ToolContext) -> ToolAnswer {
        var isDirectory: ObjCBool = false

        guard FileManager.default.fileExists(atPath: file.path, isDirectory: &isDirectory) else {
            guard isNamed else {
                return .lines(["OK: there is no config at \(file.path), so every setting has its default."])
            }

            return .failed("no such file: \(file.path)")
        }

        guard !isDirectory.boolValue else {
            return .failed("\(file.path) is a directory")
        }

        guard let data = FileManager.default.contents(atPath: file.path) else {
            return .failed("cannot read \(file.path)")
        }

        let text = ConfigText.decode(data)

        let themes = themes(in: context)
        let problems = ConfigCheck.problems(in: text, isTheme: themes.contains)

        guard problems.isEmpty else {
            return .lines(problems.map(\.description), status: ToolAnswer.failure)
        }

        let count = ConfigCheck.settingCount(in: text)

        return .lines(["OK: \(count) setting\(count == 1 ? "" : "s") set"])
    }

    private static func backup(_ folder: ConfigFolder) -> ToolAnswer {
        let backup = folder.url.appending(path: "config.bak")

        // Read through a link, as the app reads the config.
        guard let data = FileManager.default.contents(atPath: folder.config.path) else {
            return .failed("there is no config at \(folder.config.path) to back up")
        }

        do {
            try data.write(to: backup, options: .atomic)
        } catch {
            return .failed("\(backup.path) could not be written: \(error.localizedDescription)")
        }

        return .lines([backup.path])
    }

    private static func reload(_ folder: ConfigFolder, in context: ToolContext) -> ToolAnswer {
        let path = ConfigReloadSignal.key(of: folder.url)

        guard context.reload(path) else {
            return .lines(
                ["No running Zutto reads \(folder.url.path): the config is read at the next launch."],
                status: ToolAnswer.nobodyAnswered
            )
        }

        return .lines(["Reloaded."])
    }
}
