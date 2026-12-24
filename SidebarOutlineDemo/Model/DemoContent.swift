//
//  DemoContent.swift
//  SidebarOutlineDemo
//

import ZuttoClient

/// What the demo starts with, chosen on its command line: `-content mixed`.
nonisolated enum DemoContent: String, CaseIterable, Sendable {
    /// Folders and workspaces mixed, with every kind of folder a drop can come to: with
    /// workspaces, collapsed, empty, and inside another one.
    case mixed

    /// Loose workspaces before folders, as Zutto's sidebar has had them, with every look
    /// a row can have: for the pictures.
    case looks

    /// Two hundred rows.
    case long

    /// One group without its header, as Zutto's sidebar has it with no machine listed.
    case plain

    var groups: [DemoNode] {
        switch self {
        case .mixed: Self.mixedGroups
        case .looks: Self.looksGroups
        case .long: Self.longGroups
        case .plain: Array(Self.mixedGroups.prefix(1))
        }
    }

    private static var mixedGroups: [DemoNode] {
        [
            group("mac", "This Mac", [
                workspace("w1"),
                folder("A", [workspace("a1"), workspace("a2")]),
                workspace("w2"),
                folder("C", isExpanded: false, [workspace("c1")]),
                workspace("w3"),
                folder("E", []),
                workspace("w4"),
                folder("N", [folder("N1", isExpanded: false, [workspace("n1")]), folder("N2", []), workspace("n2")]),
            ]),
            group("attic", "Attic", [workspace("x1"), folder("X", [workspace("x2")])]),
            group("bare", "Bare", []),
        ]
    }

    private static var looksGroups: [DemoNode] {
        var long = workspace("long", "a very long name that does not fit the sidebar")
        var badge = workspace("badge", "Needs you")
        var dot = workspace("dot", "Finished")
        var colored = workspace("colored", "Build server")
        var busy = folder("busy", called: "Collapsed", isExpanded: false, [workspace("hidden")])
        var warned = group("warned", "Attic", [workspace("x1")])
        var connecting = group("connecting", "Playground", [])

        long.item.count = 12
        badge.item.count = 2
        badge.item.signal = .needsInput
        dot.item.signal = .finished
        colored.item.symbol = "hammer"
        colored.item.color = .orange
        busy.item.signal = .needsInput
        busy.item.count = 3
        warned.item.hasWarning = true
        connecting.item.isConnecting = true

        return [
            group("mac", "This Mac", [
                workspace("plain", "Plain"),
                workspace("selected", "Selected"),
                long,
                badge,
                dot,
                colored,
                folder("open", called: "Infra", [workspace("in1", "Inside"), workspace("in2", "Inside too")]),
                busy,
                folder("empty", called: "Empty", []),
            ]),
            warned,
            connecting,
        ]
    }

    private static var longGroups: [DemoNode] {
        [
            group("mac", "This Mac", (1...20).flatMap { number in
                [
                    workspace("w\(number)"),
                    folder("F\(number)", (1...8).map { workspace("f\(number)-\($0)") }),
                ]
            }),
        ]
    }

    private static func workspace(_ id: String, _ name: String? = nil) -> DemoNode {
        DemoNode(item: DemoItem(id: id, kind: .workspace, name: name ?? id))
    }

    private static func folder(_ id: String, called name: String? = nil, isExpanded: Bool = true, _ children: [DemoNode]) -> DemoNode {
        DemoNode(item: DemoItem(id: id, kind: .folder, name: name ?? id), isExpanded: isExpanded, children: children)
    }

    private static func group(_ id: String, _ name: String, _ children: [DemoNode]) -> DemoNode {
        DemoNode(item: DemoItem(id: id, kind: .group, name: name), children: children)
    }
}
