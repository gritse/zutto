// swift-tools-version: 6.2

import PackageDescription

// Builds `hangar-session` for Linux, and the session side's tests with it
// (`build.sh`, `docs/server-research.md` section 12.8). The app and the `hangar-session`
// inside it are built by Xcode: this package is for Linux alone.
//
// The sources are not here. `Sources/` and `Tests/` hold links to
// `Hangar/Terminal/Relay/`, `HangarSession/`, `HangarTests/Terminal/Relay/` and
// `HangarTests/Support/Relay/`.
//
// The target is named `Hangar`, so that `@testable import Hangar` in the session
// side's tests means the same module here as in Xcode's build.

// SwiftTerm at the revision Xcode builds the app with. `build.sh` compares the two.
let swiftTermRevision = "6d86d9f71f350b9f98c8b32093773dfedfa2ed4c"

// The app's Swift settings, as Xcode passes them for `SWIFT_VERSION = 5.0`,
// `SWIFT_UPCOMING_FEATURE_MEMBER_IMPORT_VISIBILITY` and `SWIFT_APPROACHABLE_CONCURRENCY`:
// a file of `Relay/` has to mean the same in all three programs.
let settings: [SwiftSetting] = [
    .swiftLanguageMode(.v5),
    .enableUpcomingFeature("MemberImportVisibility"),
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .enableUpcomingFeature("InferIsolatedConformances"),
    .enableUpcomingFeature("InferSendableFromCaptures"),
    .enableUpcomingFeature("GlobalActorIsolatedTypesUsability"),
    .enableUpcomingFeature("DisableOutwardActorInference"),
]

let package = Package(
    name: "HangarSessionPackage",
    platforms: [.macOS("26.6")],
    products: [
        .executable(name: "hangar-session", targets: ["Hangar"]),
    ],
    dependencies: [
        .package(url: "https://github.com/gritse/SwiftTerm", revision: swiftTermRevision),

        // The static Linux SDK has no testing library, so Swift Testing comes as a
        // package, at the toolchain's release, which is Xcode's (`build.sh` checks).
        .package(url: "https://github.com/swiftlang/swift-testing", exact: "6.4.2"),
    ],
    targets: [
        .executableTarget(
            name: "Hangar",
            dependencies: [.product(name: "SwiftTerm", package: "SwiftTerm")],
            swiftSettings: settings + [.defaultIsolation(MainActor.self)]
        ),
        .testTarget(
            name: "HangarTests",
            dependencies: [
                "Hangar",
                .product(name: "SwiftTerm", package: "SwiftTerm"),
                .product(name: "Testing", package: "swift-testing"),
            ],
            swiftSettings: settings
        ),
    ]
)
