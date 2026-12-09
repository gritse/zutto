//
//  ConfigFolderTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto

struct ConfigFolderTests {
    @Test func settingsAndThemesAreAtTheTopOfTheFolder() {
        let folder = ConfigFolder(url: URL(filePath: "/Users/me/.config/zutto", directoryHint: .isDirectory))

        #expect(folder.config.path == "/Users/me/.config/zutto/config")
        #expect(folder.themes.path == "/Users/me/.config/zutto/themes")
    }

    @Test func listOfRemoteMachinesIsBesideTheSettings() {
        let folder = ConfigFolder(url: URL(filePath: "/Users/me/.config/zutto", directoryHint: .isDirectory))

        #expect(folder.remotes.path == "/Users/me/.config/zutto/remotes.json")
    }
}
