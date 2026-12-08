// swift-tools-version: 6.2

import PackageDescription

// The session side of a tab on the relay: what holds the shell behind the relay, the
// session protocol, and what makes a session a process of its own. The app links
// `HangarRelay` and speaks the protocol to its sessions; Hangar Agent, the app inside
// it, links it too and is the daemon and the program of a session on a Mac, started as
// `Hangar Agent session`. Xcode's `hangar-session` target, which compiles
// `HangarSession/` beside the package, is the tool for Linux machines and for the
// tests. `Sources/HangarSession` is a link to that folder, for the Linux build.
//
// The same manifest builds `hangar-session` for Linux (`build.sh`), which sets
// `HANGAR_LINUX_BUILD`. Only then does the package have the program as a target of
// its own: in Xcode the program is Xcode's target, and a second product of the same
// name would be built into the same folder. And only then does Swift Testing come as
// a package: the static Linux SDK has no testing library, and Xcode has its own.

let isLinuxBuild = Context.environment["HANGAR_LINUX_BUILD"] != nil

// The app's Swift settings, as Xcode passes them for `SWIFT_VERSION = 5.0`,
// `SWIFT_UPCOMING_FEATURE_MEMBER_IMPORT_VISIBILITY` and `SWIFT_APPROACHABLE_CONCURRENCY`,
// so that the code here means what the app's code means. Nothing here has the app's
// default isolation, `MainActor`: the session side never runs on the main actor.
let settings: [SwiftSetting] = [
    .swiftLanguageMode(.v5),
    .enableUpcomingFeature("MemberImportVisibility"),
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .enableUpcomingFeature("InferIsolatedConformances"),
    .enableUpcomingFeature("InferSendableFromCaptures"),
    .enableUpcomingFeature("GlobalActorIsolatedTypesUsability"),
    .enableUpcomingFeature("DisableOutwardActorInference"),
]

let swiftTerm: Target.Dependency = .product(name: "SwiftTerm", package: "SwiftTerm")

// Swift Testing as a package, at the toolchain's release, which is Xcode's
// (`build.sh` checks), on Linux alone.
let testing: [Target.Dependency] = isLinuxBuild ? [.product(name: "Testing", package: "swift-testing")] : []

var products: [Product] = [
    .library(name: "HangarRelay", targets: ["HangarRelay"]),
    .library(name: "HangarRelayTestSupport", targets: ["HangarRelayTestSupport"]),
]

var dependencies: [Package.Dependency] = [
    // The tag the app takes SwiftTerm at, on the fork's `hangar` branch: Xcode's
    // `Package.resolved` and this package's name the same revision of it (`build.sh` checks).
    .package(url: "https://github.com/gritse/SwiftTerm", exact: "1.99.6-hangar.1"),
]

var targets: [Target] = [
    // `Daemon/` is what Hangar's daemon on a Mac and the app speak to each other,
    // and is left out of the Linux build, as are its tests.
    .target(
        name: "HangarRelay",
        dependencies: [swiftTerm],
        exclude: isLinuxBuild ? ["Daemon"] : [],
        swiftSettings: settings
    ),

    // What the session side's tests share, and the app's tests use too. Its
    // `Daemon/`, the samples of what the daemon says, is left out with the rest.
    .target(
        name: "HangarRelayTestSupport",
        dependencies: ["HangarRelay", swiftTerm] + testing,
        exclude: isLinuxBuild ? ["Daemon"] : [],
        swiftSettings: settings
    ),

    .testTarget(
        name: "HangarRelayTests",
        dependencies: ["HangarRelay", "HangarRelayTestSupport", swiftTerm] + testing,
        exclude: isLinuxBuild ? ["Daemon"] : [],
        swiftSettings: settings
    ),
]

if isLinuxBuild {
    products.append(.executable(name: "hangar-session", targets: ["HangarSession"]))

    dependencies.append(.package(url: "https://github.com/swiftlang/swift-testing", exact: "6.4.2"))

    // The program has the app's default isolation, as Xcode's target has.
    targets.append(
        .executableTarget(
            name: "HangarSession",
            dependencies: ["HangarRelay"],
            swiftSettings: settings + [.defaultIsolation(MainActor.self)]
        )
    )
}

let package = Package(
    name: "HangarRelay",
    platforms: [.macOS("26.6")],
    products: products,
    dependencies: dependencies,
    targets: targets
)
