// swift-tools-version: 6.2

import PackageDescription

// The session side of a tab on the relay: what holds the shell behind the relay, the
// session protocol, and what makes a session a process of its own. The app links
// `ZuttoRelay` and speaks the protocol to its sessions; Zutto Agent, the app inside
// it, links it too and is the daemon and the program of a session on a Mac, started as
// `Zutto Agent session`. Xcode's `zutto-session` target, which compiles
// `ZuttoSession/` beside the package, is the tool for Linux machines and for the
// tests. `Sources/ZuttoSession` is a link to that folder, for the Linux build.
// `ZuttoAgent` is what Zutto Agent's program is made of: the daemon, the catalog it
// keeps and the holders of its sessions. The program itself, `ZuttoAgent/main.swift`
// beside the package, is Xcode's `Zutto Agent` target; `zutto-session` takes the
// agent's words on a socket of its own too, on both systems.
//
// `ZuttoProtocol` is what both ends say, and the values it is made of: the session
// protocol, the catalog's, and what travels in them. `ZuttoRelay` depends on it and
// hands it on, so that whoever imports `ZuttoRelay` has both. It also builds for iOS,
// for an app there to link: it needs nothing of the machine it runs on, has no `#if`,
// and names nothing of the other targets.
//
// `ZuttoClient` is what an app that shows sessions does with the protocols, below its
// screens: it follows the agents, has the way to a machine as a protocol, speaks to a
// session, stands between a session and the app's terminal view, and says what a
// program's status means. The app links it. It depends on `ZuttoProtocol` alone of
// these, and is the other target that builds for iOS; it is not built for Linux.
// `build.sh` looks through both for what their rules forbid and builds them for iOS
// on a Mac (`--check-ios`), as nothing else does, and `ZuttoPush` with them.
//
// `ZuttoPush` is how a message to a phone is sealed by a machine's agent and opened on the
// phone, and what it says. It depends on none of these and brings no terminal, so that what
// opens a message on a phone links it alone. It builds for macOS, iOS and Linux: with the
// system's CryptoKit, and for Linux with swift-crypto, which has the same names and which
// only the Linux build takes, so that no app has cryptography but the system's.
//
// The same manifest builds `zutto-session` for Linux (`build.sh`), which sets
// `ZUTTO_LINUX_BUILD`. Only then does the package have the program as a target of
// its own: in Xcode the program is Xcode's target, and a second product of the same
// name would be built into the same folder. And only then does Swift Testing come as
// a package: the static Linux SDK has no testing library, and Xcode has its own.

let isLinuxBuild = Context.environment["ZUTTO_LINUX_BUILD"] != nil

// The app's Swift settings, as Xcode passes them for `SWIFT_VERSION = 5.0`,
// `SWIFT_UPCOMING_FEATURE_MEMBER_IMPORT_VISIBILITY` and `SWIFT_APPROACHABLE_CONCURRENCY`,
// so that the code here means what the app's code means. The session side has none of
// the app's default isolation, `MainActor`: it never runs on the main actor. Zutto
// Agent's library and the program for Linux add it, as their Xcode targets have it.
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

// Swift Testing as a package, at the release of the toolchain that builds for Linux
// (`build.sh` checks), on Linux alone.
let testing: [Target.Dependency] = isLinuxBuild ? [.product(name: "Testing", package: "swift-testing")] : []

// Zutto Agent's build number and Zutto's version for the Linux program, which
// `build.sh` reads from the project and sets: Xcode's builds have none, and need none.
let agentNumber = Context.environment["ZUTTO_AGENT_NUMBER"]
let agentVersion = Context.environment["ZUTTO_AGENT_VERSION"]

var products: [Product] = [
    .library(name: "ZuttoProtocol", targets: ["ZuttoProtocol"]),
    .library(name: "ZuttoPush", targets: ["ZuttoPush"]),
    .library(name: "ZuttoRelay", targets: ["ZuttoRelay"]),
    .library(name: "ZuttoRelayTestSupport", targets: ["ZuttoRelayTestSupport"]),
    .library(name: "ZuttoAgent", targets: ["ZuttoAgent"]),
    .library(name: "ZuttoAgentTestSupport", targets: ["ZuttoAgentTestSupport"]),
]

var dependencies: [Package.Dependency] = [
    // The tag the app takes SwiftTerm at, on the fork's `hangar` branch: Xcode's
    // `Package.resolved` and this package's name the same revision of it (`build.sh` checks).
    .package(url: "https://github.com/gritse/SwiftTerm", exact: "1.99.6-hangar.18"),
]

// What is macOS's alone is in a folder `Mac/` of its own in a target, which the Linux
// build leaves out, and what is Linux's alone in one called `Linux/`, which the others do.
let macOnly = isLinuxBuild ? ["Mac"] : []

var targets: [Target] = [
    // What both ends say, and the values it is made of. It builds for iOS too: the
    // package names iOS as a platform for it and for `ZuttoClient`.
    .target(
        name: "ZuttoProtocol",
        dependencies: [swiftTerm],
        swiftSettings: settings
    ),

    // A message to a phone, sealed and opened. Each build leaves out the folder that names
    // the other systems' cryptography.
    .target(
        name: "ZuttoPush",
        dependencies: isLinuxBuild ? [.product(name: "Crypto", package: "swift-crypto")] : [],
        exclude: isLinuxBuild ? ["Apple"] : ["Linux"],
        swiftSettings: settings
    ),

    .testTarget(
        name: "ZuttoPushTests",
        dependencies: ["ZuttoPush"] + testing,
        exclude: ["push-vectors.json"],
        swiftSettings: settings
    ),

    // `Daemon/` is what Zutto's daemon and the app speak to each other; its `Mac/`
    // is what only a Mac has: a bundle's build, the stable link, the login job.
    .target(
        name: "ZuttoRelay",
        dependencies: ["ZuttoProtocol", swiftTerm, "ZuttoAgentNumber", "ZuttoDeflate"],
        exclude: isLinuxBuild ? ["Daemon/Mac"] : [],
        swiftSettings: settings
    ),

    // What the session side's tests share, and the app's tests use too.
    .target(
        name: "ZuttoRelayTestSupport",
        dependencies: ["ZuttoRelay", swiftTerm] + testing,
        swiftSettings: settings
    ),

    .testTarget(
        name: "ZuttoRelayTests",
        dependencies: ["ZuttoRelay", "ZuttoRelayTestSupport", swiftTerm] + testing,
        exclude: isLinuxBuild ? ["Daemon/Mac"] : [],
        swiftSettings: settings
    ),

    // Zutto Agent's build number and Zutto's version, compiled in where they were
    // handed.
    .target(
        name: "ZuttoAgentNumber",
        cSettings: (agentNumber.map { [.define("ZUTTO_AGENT_NUMBER", to: $0)] } ?? [])
            + (agentVersion.map { [.define("ZUTTO_AGENT_VERSION", to: $0)] } ?? [])
    ),

    // What compresses the pictures a window is sent, over the system's zlib, which the
    // program for Linux links from the static Linux SDK.
    .target(
        name: "ZuttoDeflate",
        linkerSettings: [.linkedLibrary("z")]
    ),

    // What Zutto Agent's program is made of. The program has the app's default
    // isolation, as Xcode's target has, and so has what it is made of.
    .target(
        name: "ZuttoAgent",
        dependencies: ["ZuttoRelay", "ZuttoPush"],
        exclude: isLinuxBuild ? ["Mac"] : ["Linux"],
        swiftSettings: settings + [.defaultIsolation(MainActor.self)]
    ),

    // What the agent's tests share, and the app's tests use too.
    .target(
        name: "ZuttoAgentTestSupport",
        dependencies: ["ZuttoAgent", "ZuttoRelay", "ZuttoRelayTestSupport"] + testing,
        swiftSettings: settings
    ),

    .testTarget(
        name: "ZuttoAgentTests",
        dependencies: ["ZuttoAgent", "ZuttoAgentTestSupport", "ZuttoRelay", "ZuttoRelayTestSupport"] + testing,
        exclude: macOnly,
        swiftSettings: settings
    ),
]

// What an app that shows sessions does below its screens, for the Mac and for iOS. It
// writes to the system's log and takes SwiftTerm's view of a system, neither of which
// Linux has, and is not built there.
if !isLinuxBuild {
    products.append(.library(name: "ZuttoClient", targets: ["ZuttoClient"]))

    // The app's default isolation, as its code had in the app, and complete
    // concurrency checking: what it asks of whoever fills its protocols is asked on
    // the main actor, and in Swift 5 mode only this checking holds the library itself
    // to that. What it finds is a warning, which every build says. `build.sh`'s check
    // that the library builds for iOS sets `ZUTTO_WARNINGS_FAIL`, and a warning in the
    // library is an error there: the check stops at one, and a build of the app with
    // another Xcode, which may warn of something new, does not.
    let warningsFail = Context.environment["ZUTTO_WARNINGS_FAIL"] != nil

    targets.append(
        .target(
            name: "ZuttoClient",
            dependencies: ["ZuttoProtocol", swiftTerm],
            swiftSettings: settings
                + [.defaultIsolation(MainActor.self), .enableUpcomingFeature("StrictConcurrency")]
                + (warningsFail ? [.treatAllWarnings(as: .error)] : [])
        )
    )
}

if isLinuxBuild {
    products.append(.executable(name: "zutto-session", targets: ["ZuttoSession"]))

    dependencies.append(.package(url: "https://github.com/swiftlang/swift-testing", exact: "6.4.4"))

    // The version Xcode's `Package.resolved` has, where the app for iOS brings it
    // (`build.sh` checks).
    dependencies.append(.package(url: "https://github.com/apple/swift-crypto.git", exact: "5.4.0"))

    // The program has the app's default isolation, as Xcode's target has.
    targets.append(
        .executableTarget(
            name: "ZuttoSession",
            dependencies: ["ZuttoRelay", "ZuttoAgent"],
            swiftSettings: settings + [.defaultIsolation(MainActor.self)]
        )
    )
}

let package = Package(
    name: "ZuttoRelay",
    platforms: [.macOS("27.0"), .iOS("27.0")],
    products: products,
    dependencies: dependencies,
    targets: targets
)
