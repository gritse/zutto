//
//  WorkspaceIconChoice.swift
//  Zutto
//

/// An icon the person can give a workspace: one SF Symbol out of a fixed list, the
/// same in every app, so that each shows what the other chose.
public nonisolated struct WorkspaceIconChoice: Hashable, Sendable {
    /// The name of the SF Symbol.
    public let symbol: String

    /// The icon with that symbol name, or `nil` when the list does not have it: a name
    /// that a version with another list gave a workspace is not an icon here.
    public init?(symbol: String) {
        guard Self.symbols.contains(symbol) else {
            return nil
        }

        self.symbol = symbol
    }

    /// The symbol a workspace has until the person chooses one.
    public static let defaultSymbol = "terminal"

    /// Every icon there is to choose from, in the order the picker shows them: for code,
    /// for work and places, and marks.
    public static let all: [WorkspaceIconChoice] = symbols.compactMap(WorkspaceIconChoice.init(symbol:))

    private static let symbols = [
        "terminal", "apple.terminal", "chevron.left.forwardslash.chevron.right", "curlybraces", "swift",
        "hammer", "wrench.and.screwdriver", "ladybug", "ant", "testtube.2", "cpu", "server.rack",
        "externaldrive", "network", "cloud", "shippingbox", "cube", "gearshape",

        "house", "building.2", "briefcase", "book", "doc.text", "graduationcap", "globe", "cart",

        "star", "heart", "bolt", "flame", "leaf", "sparkles", "flag", "tag", "bell", "lock", "brain",
        "gamecontroller", "paintbrush", "music.note",
    ]
}
