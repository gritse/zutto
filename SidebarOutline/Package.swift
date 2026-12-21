// swift-tools-version: 6.2

import PackageDescription

// The sidebar's list: an `NSOutlineView` used from SwiftUI, whose rows are SwiftUI
// views and whose rows can be dragged into any order, folders and what is in them
// mixed. It knows nothing of Zutto, and depends on nothing.

// The app's Swift settings, as in `ZuttoRelay/Package.swift`, with the app's default
// isolation: nearly everything here is a view or what a view is made of. What is not
// says `nonisolated`.
let settings: [SwiftSetting] = [
    .swiftLanguageMode(.v5),
    .enableUpcomingFeature("MemberImportVisibility"),
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .enableUpcomingFeature("InferIsolatedConformances"),
    .enableUpcomingFeature("InferSendableFromCaptures"),
    .enableUpcomingFeature("GlobalActorIsolatedTypesUsability"),
    .enableUpcomingFeature("DisableOutwardActorInference"),
    .defaultIsolation(MainActor.self),
]

let package = Package(
    name: "SidebarOutline",
    platforms: [.macOS("27.0")],
    products: [
        .library(name: "SidebarOutline", targets: ["SidebarOutline"]),
    ],
    targets: [
        .target(name: "SidebarOutline", swiftSettings: settings),
        .testTarget(name: "SidebarOutlineTests", dependencies: ["SidebarOutline"], swiftSettings: settings),
    ]
)
