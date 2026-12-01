//
//  ConfigFolderTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar

struct ConfigFolderTests {
    @Test func settingsAndThemesAreAtTheTopOfTheFolder() {
        let folder = ConfigFolder(url: URL(filePath: "/Users/me/.config/hangar", directoryHint: .isDirectory))

        #expect(folder.config.path == "/Users/me/.config/hangar/config")
        #expect(folder.themes.path == "/Users/me/.config/hangar/themes")
    }
}
