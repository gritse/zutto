//
//  ToolCommand.swift
//  Zutto
//

/// What `zutto`, the command-line tool, was asked to do, read from its arguments.
nonisolated enum ToolCommand: Equatable, Sendable {
    /// `zutto --help`: what the tool does.
    case help

    /// `zutto --version`: the version of the Zutto the tool came with.
    case version

    /// `zutto config --help`: the config's path and format, and every setting.
    case configHelp

    /// `zutto config reference [key…]`: what the named settings take and mean, or all.
    case reference([String])

    /// `zutto config path`: the config file's path.
    case path

    /// `zutto config themes [text]`: the themes a config can name, those whose name
    /// has the text in it.
    case themes(String?)

    /// `zutto config check [file]`: what the config, or another file, says that Zutto
    /// cannot use.
    case check(String?)

    /// `zutto config backup`: the config copied to `config.bak` beside it.
    case backup

    /// `zutto reload`: the running Zutto that reads this config reads it again.
    case reload

    private static let helpWords: Set = ["help", "--help", "-h"]

    /// Reads the arguments that follow the tool's name.
    init(arguments: [String]) throws(ToolUsageError) {
        guard let first = arguments.first else {
            self = .help

            return
        }

        let rest = Array(arguments.dropFirst())

        switch first {
        case _ where Self.helpWords.contains(first):
            try Self.expectNothing(after: first, in: rest)
            self = .help

        case "version", "--version":
            try Self.expectNothing(after: first, in: rest)
            self = .version

        case "reload":
            try Self.expectNothing(after: first, in: rest)
            self = .reload

        case "config":
            self = try Self.config(rest)

        default:
            throw ToolUsageError("no such command: \(first)")
        }
    }

    private static func config(_ arguments: [String]) throws(ToolUsageError) -> ToolCommand {
        guard let first = arguments.first, !helpWords.contains(first) else {
            try expectNothing(after: "config", in: Array(arguments.dropFirst()))

            return .configHelp
        }

        let rest = Array(arguments.dropFirst())

        if let option = rest.first(where: { $0.hasPrefix("-") }) {
            throw ToolUsageError("config \(first): no such option: \(option)")
        }

        switch first {
        case "reference":
            return .reference(rest)

        case "path":
            try expectNothing(after: "config path", in: rest)
            return .path

        case "backup":
            try expectNothing(after: "config backup", in: rest)
            return .backup

        case "themes":
            try expectAtMostOne(after: "config themes", in: rest)
            return .themes(rest.first)

        case "check":
            try expectAtMostOne(after: "config check", in: rest)
            return .check(rest.first)

        default:
            throw ToolUsageError("no such config command: \(first)")
        }
    }

    private static func expectNothing(after command: String, in rest: [String]) throws(ToolUsageError) {
        guard rest.isEmpty else {
            throw ToolUsageError("\(command) takes no arguments")
        }
    }

    private static func expectAtMostOne(after command: String, in rest: [String]) throws(ToolUsageError) {
        guard rest.count <= 1 else {
            throw ToolUsageError("\(command) takes one argument at most")
        }
    }
}
