//
//  AppResourcesTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import HangarKit

/// The resources in `Hangar/` are the app's, where `Bundle.main` finds them, and not
/// the framework's: the project excludes them from `HangarKit` and has them in the app
/// file by file (`.claude/rules/project-structure.md`, `HangarProgram/`). A file that
/// is in an excluded folder and missing from the app's list fails here. The project's
/// list is read from the sources the tests were built from.
struct AppResourcesTests {
    /// The checkout the tests were built from.
    private static let repository = URL(filePath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()

    private static let sources = repository.appending(path: "Hangar")

    /// What the `Hangar` folder entry excludes from `HangarKit`, as the project file
    /// says it.
    private static func excludedFromTheFramework() throws -> [String] {
        let project = try String(contentsOf: repository.appending(path: "Hangar.xcodeproj/project.xcproj"), encoding: .utf8)
        let list = try #require(project.firstMatch(of: #/"target": "HangarKit",\s*"exclusions": \[([^\]]*)\]/#))

        return list.1.matches(of: #/"([^"]+)"/#).map { String($0.1) }
    }

    /// What the app has to carry for an excluded entry: the files of a folder, a
    /// file, and the compiled catalog for an asset catalog.
    private static func resources(for entry: String) throws -> [String] {
        let url = sources.appending(path: entry)
        let isFolder = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true

        if entry.hasSuffix(".xcassets") {
            return ["Assets.car"]
        }

        guard isFolder else {
            return [url.lastPathComponent]
        }

        return try FileManager.default.contentsOfDirectory(atPath: url.path).filter { !$0.hasPrefix(".") }
    }

    @Test func everyResourceTheFrameworkLeavesOutIsInTheApp() throws {
        let entries = try Self.excludedFromTheFramework().filter { $0 != "Info.plist" }

        #expect(!entries.isEmpty)

        for entry in entries {
            #expect(FileManager.default.fileExists(atPath: Self.sources.appending(path: entry).path), "\(entry) is not in Hangar/")

            for resource in try Self.resources(for: entry) {
                #expect(Bundle.main.url(forResource: resource, withExtension: nil) != nil, "\(entry): \(resource) is not in the app")
            }
        }
    }

    /// A Swift file in a folder that is left out of the framework would be compiled
    /// by nobody.
    @Test func foldersTheFrameworkLeavesOutHoldNoCode() throws {
        for entry in try Self.excludedFromTheFramework() {
            let found = FileManager.default.enumerator(atPath: Self.sources.appending(path: entry).path)
            let code = (found?.allObjects as? [String] ?? []).filter { $0.hasSuffix(".swift") }

            #expect(code.isEmpty, "\(entry) holds \(code)")
        }
    }
}
