//
//  StorageLocationsTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import HangarKit

/// Where the app keeps its files, with and without `HANGAR_HOME`. Nothing here touches a file.
struct StorageLocationsTests {
    @Test func environmentWithoutTheVariableGivesThePersonsOwnPlaces() {
        #expect(StorageLocations(environment: [:]) == .standard)
        #expect(StorageLocations(environment: ["HOME": "/Users/me"]) == .standard)
    }

    @Test func emptyVariableGivesThePersonsOwnPlaces() {
        #expect(StorageLocations(environment: ["HANGAR_HOME": ""]) == .standard)
    }

    @Test func personsOwnPlacesAreTheConfigFolderAndApplicationSupport() {
        let home = FileManager.default.homeDirectoryForCurrentUser.path

        #expect(StorageLocations.standard.configDirectory.path == home + "/.config/hangar")
        #expect(StorageLocations.standard.layoutFile.path == home + "/Library/Application Support/Hangar/layout.json")
    }

    @Test func variableMovesTheConfigAndTheLayoutIntoItsFolder() {
        let locations = StorageLocations(environment: ["HANGAR_HOME": "/tmp/hangar-scratch"])

        #expect(locations.configDirectory.path == "/tmp/hangar-scratch")
        #expect(locations.layoutFile.path == "/tmp/hangar-scratch/layout.json")
    }

    @Test func folderWithATrailingSlashIsTheSameFolder() {
        let locations = StorageLocations(environment: ["HANGAR_HOME": "/tmp/hangar-scratch/"])

        #expect(locations.configDirectory.path == "/tmp/hangar-scratch")
        #expect(locations.layoutFile.path == "/tmp/hangar-scratch/layout.json")
    }

    @Test func tildeStandsForTheHomeDirectory() {
        let locations = StorageLocations(environment: ["HANGAR_HOME": "~/hangar-scratch"])

        #expect(locations.layoutFile.path == NSHomeDirectory() + "/hangar-scratch/layout.json")
    }
}
