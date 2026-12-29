//
//  StorageLocationsTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto

/// Where the app keeps its files, with and without `ZUTTO_HOME`. Nothing here touches a file.
struct StorageLocationsTests {
    @Test func environmentWithoutTheVariableGivesThePersonsOwnPlaces() {
        #expect(StorageLocations(environment: [:]) == .standard)
        #expect(StorageLocations(environment: ["HOME": "/Users/me"]) == .standard)
    }

    @Test func emptyVariableGivesThePersonsOwnPlaces() {
        #expect(StorageLocations(environment: ["ZUTTO_HOME": ""]) == .standard)
    }

    @Test func personsOwnPlacesAreTheConfigFolderAndApplicationSupport() {
        let home = FileManager.default.homeDirectoryForCurrentUser.path

        #expect(StorageLocations.standard.configDirectory.path == home + "/.config/zutto")
        #expect(StorageLocations.standard.layoutFile.path == home + "/Library/Application Support/Zutto/layout.json")
        #expect(StorageLocations.standard.recentDirectoriesFile.path == home + "/Library/Application Support/Zutto/recent-directories.json")
    }

    @Test func variableMovesTheConfigAndTheLayoutIntoItsFolder() {
        let locations = StorageLocations(environment: ["ZUTTO_HOME": "/tmp/zutto-scratch"])

        #expect(locations.configDirectory.path == "/tmp/zutto-scratch")
        #expect(locations.layoutFile.path == "/tmp/zutto-scratch/layout.json")
        #expect(locations.recentDirectoriesFile.path == "/tmp/zutto-scratch/recent-directories.json")
    }

    @Test func folderWithATrailingSlashIsTheSameFolder() {
        let locations = StorageLocations(environment: ["ZUTTO_HOME": "/tmp/zutto-scratch/"])

        #expect(locations.configDirectory.path == "/tmp/zutto-scratch")
        #expect(locations.layoutFile.path == "/tmp/zutto-scratch/layout.json")
    }

    @Test func tildeStandsForTheHomeDirectory() {
        let locations = StorageLocations(environment: ["ZUTTO_HOME": "~/zutto-scratch"])

        #expect(locations.layoutFile.path == NSHomeDirectory() + "/zutto-scratch/layout.json")
    }
}
