// swift-tools-version: 6.2

import PackageDescription

// What Zutto's app for iOS does below its screens. A screen reads objects and calls
// functions, and never meets SSH, a protocol, a file or the keychain.
//
// So far it knows the machines and keeps a connection to each: it keeps them, this
// phone's key and the machines' host keys, checks what a form holds, and keeps one SSH
// connection for each machine while the app is in front. Over it it follows Zutto's
// agent on each machine, through the shared library: it says where the app stands
// with a machine, shows each machine's folders, workspaces and tabs, live, and
// attaches the one tab that is open to its session.
//
// `ZuttoEngine` has no SwiftUI, UIKit or AppKit, and builds for iOS and for macOS, so
// that its tests run on a Mac without a Simulator. `ZuttoTerminal` is for iOS alone,
// its files inside `#if os(iOS)`: it has the terminal's view, and what the engine can
// only be handed by UIKit, in the one store an app runs with: what the phone is
// called, when the app is in front and when it was left.
//
// The two shared packages are dependencies by path. Both are in the project's tree
// too, as folders of the project, and Xcode takes each once.

// The app's Swift settings, as in `ZuttoRelay/Package.swift` for `ZuttoClient`: main
// actor by default, complete concurrency checking. An import that says nothing is
// internal, so that no type of the shared libraries or of `ZuttoSSH` is in the
// interface. `ZUTTO_WARNINGS_FAIL` makes a warning an error, which
// `ZuttoMobile/check.sh` sets. `ZUTTO_SWIFT_6` builds in the Swift 6 language mode
// instead, to show that the interface means the same in both.
let warningsFail = Context.environment["ZUTTO_WARNINGS_FAIL"] != nil
let swift6 = Context.environment["ZUTTO_SWIFT_6"] != nil

// What Swift 6 has switched on by itself may not be asked for again there.
let beforeSwift6: [SwiftSetting] = [
    .enableUpcomingFeature("InferSendableFromCaptures"),
    .enableUpcomingFeature("GlobalActorIsolatedTypesUsability"),
    .enableUpcomingFeature("DisableOutwardActorInference"),
    .enableUpcomingFeature("StrictConcurrency"),
]

let settings: [SwiftSetting] = [
    .swiftLanguageMode(swift6 ? .v6 : .v5),
    .enableUpcomingFeature("MemberImportVisibility"),
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .enableUpcomingFeature("InferIsolatedConformances"),
    .enableUpcomingFeature("InternalImportsByDefault"),
    .defaultIsolation(MainActor.self),
]
    + (swift6 ? [] : beforeSwift6)
    + (warningsFail ? [.treatAllWarnings(as: .error)] : [])

let package = Package(
    name: "ZuttoEngine",
    defaultLocalization: "en",
    platforms: [.macOS("27.0"), .iOS("27.0")],
    products: [
        .library(name: "ZuttoEngine", targets: ["ZuttoEngine"]),
        .library(name: "ZuttoTerminal", targets: ["ZuttoTerminal"]),
    ],
    dependencies: [
        .package(path: "../ZuttoRelay"),
        .package(path: "../ZuttoSSH"),

        // The terminal library, at the tag `ZuttoRelay` takes it at, which
        // `ZuttoMobile/check.sh` compares: the two are one package in every build.
        .package(url: "https://github.com/gritse/SwiftTerm", exact: "1.99.6-hangar.18"),
    ],
    targets: [
        .target(
            name: "ZuttoEngine",
            dependencies: [
                .product(name: "ZuttoClient", package: "ZuttoRelay"),
                .product(name: "ZuttoProtocol", package: "ZuttoRelay"),
                .product(name: "ZuttoPush", package: "ZuttoRelay"),
                .product(name: "ZuttoSSH", package: "ZuttoSSH"),
            ],
            resources: [.process("Resources")],
            swiftSettings: settings
        ),

        // The terminal's view is SwiftTerm's, and what stands between it and a
        // session is the shared library's shell.
        .target(
            name: "ZuttoTerminal",
            dependencies: [
                "ZuttoEngine",
                .product(name: "ZuttoClient", package: "ZuttoRelay"),
                .product(name: "ZuttoProtocol", package: "ZuttoRelay"),
                .product(name: "SwiftTerm", package: "SwiftTerm"),
            ],
            swiftSettings: settings
        ),

        // The golden files are copied as they are: a kept file is compared byte by byte.
        // So is what a machine's list says, which the Mac app's tests read too.
        // The shared library is named for its time that a test moves, and for the
        // words an agent is run with, which only it makes.
        .testTarget(
            name: "ZuttoEngineTests",
            dependencies: [
                "ZuttoEngine",
                .product(name: "ZuttoClient", package: "ZuttoRelay"),
                .product(name: "ZuttoProtocol", package: "ZuttoRelay"),
                .product(name: "ZuttoPush", package: "ZuttoRelay"),
                .product(name: "ZuttoSSH", package: "ZuttoSSH"),
            ],
            resources: [.copy("Golden"), .copy("Listing")],
            swiftSettings: settings
        ),

        .testTarget(
            name: "ZuttoTerminalTests",
            dependencies: [
                "ZuttoTerminal",
                "ZuttoEngine",
                .product(name: "ZuttoClient", package: "ZuttoRelay"),
                .product(name: "ZuttoProtocol", package: "ZuttoRelay"),
                .product(name: "SwiftTerm", package: "SwiftTerm"),
            ],
            swiftSettings: settings
        ),

        // The engine against an `sshd` of the test's own, on a Mac: its public interface,
        // and a machine's connection as the shared library asks for it.
        .testTarget(
            name: "ZuttoEngineLiveTests",
            dependencies: [
                "ZuttoEngine",
                .product(name: "ZuttoClient", package: "ZuttoRelay"),
                .product(name: "ZuttoProtocol", package: "ZuttoRelay"),
                .product(name: "ZuttoPush", package: "ZuttoRelay"),
                .product(name: "ZuttoSSH", package: "ZuttoSSH"),
            ],
            swiftSettings: settings
        ),
    ]
)
