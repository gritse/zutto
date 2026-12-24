// swift-tools-version: 6.2

import PackageDescription

// SSH for an app: one logged-in connection to a machine, on which programs are run,
// each with its standard input and output as a stream of bytes. It knows nothing of
// Zutto, and nothing in it is worded for a person: what went wrong is a value, which
// whoever uses it words.
//
// It is the only place that knows an SSH library, apple/swift-nio-ssh on
// Network.framework. Every file says `internal import` for the library's modules, and
// `InternalImportsByDefault` makes an import without a word internal too, so the
// compiler refuses a public declaration that names one of their types: none of them
// is in the interface, and whoever links `ZuttoSSH` imports no module of NIO.
//
// The libraries are taken at exact versions. What they bring with them is in
// `Package.resolved` here and in Xcode's, which have to name the same revisions
// (`ZuttoMobile/check.sh` compares them).
//
// It builds for iOS, which the app is for, and for macOS, so that its tests run on a
// Mac against the system's own `sshd`, which only a Mac can start.

// The app's Swift settings, as in `ZuttoRelay/Package.swift`, without a default
// isolation: nothing here runs on the main actor. Complete concurrency checking, as
// `ZuttoClient` has: in Swift 5 mode only that holds the code to what it says of
// threads. What it finds is a warning; `ZUTTO_WARNINGS_FAIL` makes a warning in the
// library an error, which `ZuttoMobile/check.sh` sets.
let warningsFail = Context.environment["ZUTTO_WARNINGS_FAIL"] != nil

let settings: [SwiftSetting] = [
    .swiftLanguageMode(.v5),
    .enableUpcomingFeature("MemberImportVisibility"),
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .enableUpcomingFeature("InferIsolatedConformances"),
    .enableUpcomingFeature("InferSendableFromCaptures"),
    .enableUpcomingFeature("GlobalActorIsolatedTypesUsability"),
    .enableUpcomingFeature("DisableOutwardActorInference"),
    .enableUpcomingFeature("StrictConcurrency"),
]

let nio: [Target.Dependency] = [
    .product(name: "NIOCore", package: "swift-nio"),
    .product(name: "NIOSSH", package: "swift-nio-ssh"),
    .product(name: "NIOTransportServices", package: "swift-nio-transport-services"),
]

let package = Package(
    name: "ZuttoSSH",
    platforms: [.macOS("27.0"), .iOS("27.0")],
    products: [
        .library(name: "ZuttoSSH", targets: ["ZuttoSSH"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-nio-ssh.git", exact: "0.15.5"),
        .package(url: "https://github.com/apple/swift-nio.git", exact: "2.106.1"),
        .package(url: "https://github.com/apple/swift-nio-transport-services.git", exact: "1.28.1"),
    ],
    targets: [
        .target(
            name: "ZuttoSSH",
            dependencies: nio,
            swiftSettings: settings
                + [.enableUpcomingFeature("InternalImportsByDefault")]
                + (warningsFail ? [.treatAllWarnings(as: .error)] : [])
        ),

        // The tests play a server with the library's own server side, so they name its
        // modules themselves.
        .testTarget(
            name: "ZuttoSSHTests",
            dependencies: ["ZuttoSSH"] + nio,
            swiftSettings: settings
        ),
    ]
)
