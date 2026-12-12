//
//  ToolCommandTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto

/// Which arguments `zutto` reads as which command, and which it refuses.
struct ToolCommandTests {
    @Test(arguments: [
        ([], ToolCommand.help),
        (["--help"], .help),
        (["-h"], .help),
        (["help"], .help),
        (["--version"], .version),
        (["reload"], .reload),
        (["config"], .configHelp),
        (["config", "--help"], .configHelp),
        (["config", "reference"], .reference([])),
        (["config", "reference", "font-size", "theme"], .reference(["font-size", "theme"])),
        (["config", "path"], .path),
        (["config", "themes"], .themes(nil)),
        (["config", "themes", "dra"], .themes("dra")),
        (["config", "check"], .check(nil)),
        (["config", "check", "/tmp/c"], .check("/tmp/c")),
        (["config", "backup"], .backup),
    ])
    func argumentsAreRead(arguments: [String], command: ToolCommand) throws {
        #expect(try ToolCommand(arguments: arguments) == command)
    }

    @Test(arguments: [
        ["daemon"],
        ["config", "set", "font-size", "15"],
        ["reload", "now"],
        ["config", "path", "x"],
        ["config", "check", "a", "b"],
        ["config", "check", "--fix"],
        ["--version", "x"],
    ])
    func otherArgumentsAreRefused(arguments: [String]) {
        #expect(throws: ToolUsageError.self) {
            try ToolCommand(arguments: arguments)
        }
    }
}
