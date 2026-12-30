//
//  Golden.swift
//  ZuttoEngineTests
//

import Foundation
@testable import ZuttoEngine

/// The golden files: one for each format the engine keeps, as that format's app wrote
/// it, and what each says.
enum Golden {
    static let machines = file("machines-1.json")
    static let knownHosts = file("known-hosts-1.json")
    static let phoneKey = file("phone-key-1.json")
    static let installation = file("installation-1.json")

    static let unfinished = file("unfinished-1.json")

    static let push = file("push-1.json")
    static let shared = file("push-keys-1.json")

    static let records = [
        MachineRecord(
            id: Machine.ID(rawValue: "5B1D2C3E-4F5A-4B6C-8D7E-9F0A1B2C3D4E"),
            name: "Workshop", host: "workshop.example", port: 22, user: "me", system: .linux
        ),
        MachineRecord(
            id: Machine.ID(rawValue: "0E9D8C7B-6A5F-4E3D-9C2B-1A0F9E8D7C6B"),
            name: "Żółw’s Mac 🐢", host: "fd00::2", port: 2222, user: "zoë", system: .mac
        ),
    ]

    static let hosts = [
        KnownHost(host: "workshop.example", port: 22, key: "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAILvsbI8wVdYlJ61B/r+UMP0QGzUz6A948qMiQ0NN7frv"),
    ]

    static let keyLine = "ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAIbmlzdHAyNTYAAABBBAL80xWjr9ilZPZ7wsfLIQSBySxkOLr9kS0GgrSp5DubbRaMQJPrW86x8/zbFMRS8dsZhFmXdOIvl42n+U1moX8= Zutto on iPhone, 2026-12-24"

    static let installationID = "7C9E6679-7425-40DE-944B-E07FC1F90AE7"

    private static func file(_ name: String) -> Data {
        let folder = Bundle.module.url(forResource: "Golden", withExtension: nil)!

        return try! Data(contentsOf: folder.appending(path: name))
    }
}
