//
//  ShortcutsTable.swift
//  Zutto
//

import Foundation

/// What the Shortcuts tab lists: every command under its menu, and the lines of the
/// config that put something else on keys, which the window only shows.
nonisolated struct ShortcutsTable: Equatable, Sendable {
    /// A menu with its commands, in its order.
    nonisolated struct Section: Identifiable, Sendable {
        let title: LocalizedStringResource
        let commands: [AppCommand]

        var id: String { title.key }
    }

    /// A line of the config that is only shown. The id is its own among all of them, as they
    /// are rows of one list, and the same line may be there twice.
    nonisolated struct Line: Equatable, Identifiable, Sendable {
        let id: String
        let text: String

        static func lines(_ texts: [String], group: String) -> [Line] {
            texts.enumerated().map { Line(id: "\(group) \($0)", text: $1) }
        }
    }

    static let sections = [
        Section(title: "Zutto", commands: [
            .checkForUpdates, .openSettings, .openConfig, .reloadConfig, .configureWithClaude, .renewSessions, .endEverything,
        ]),
        Section(title: "File", commands: [
            .newTab, .newSplit(.right), .newSplit(.down), .newSplit(.left), .newSplit(.up), .newWorkspace, .newFolder, .importClaudeSessions,
            .closeTab, .closeOtherTabs, .closeTabsToTheRight, .closeWorkspace, .closeWindow,
        ]),
        Section(title: "Edit", commands: [
            .startSearch, .navigateSearch(.next), .navigateSearch(.previous), .searchSelection, .endSearch,
        ]),
        Section(title: "View", commands: [.clearScreen, .showContextMenu, .toggleSidebar]),
        Section(title: "Window", commands: [.nextTab, .previousTab]
            + AppCommand.tabPositions.map(AppCommand.goToTab)
            + [
                .lastTab, .goToSplit(.previous), .goToSplit(.next),
                .goToSplit(.left), .goToSplit(.right), .goToSplit(.up), .goToSplit(.down),
                .movePane(.left), .movePane(.right), .movePane(.up), .movePane(.down), .movePaneToNewTab, .unsplitAll,
                .reattachTab, .detachTab, .reconnectTab, .nextWorkspace, .previousWorkspace,
            ]),
    ]

    let keybindings: Keybindings

    /// The config's lines that type text, as they are written.
    let textLines: [Line]

    /// The config's lines Zutto cannot read.
    let unreadableLines: [Line]

    init(config: Config) {
        let lines = config.own["keybind"] ?? []

        keybindings = config.keybindings

        let texts = lines.filter { line in
            if case .text = Keybindings.binding(of: line)?.action { true } else { false }
        }

        textLines = Line.lines(texts, group: "text")
        unreadableLines = Line.lines(lines.filter { Keybindings.binding(of: $0) == nil }, group: "unreadable")
    }

    /// The keys a command has without the config, which its reset gives it back.
    static func defaultKeys(of command: AppCommand) -> KeyStroke? {
        defaults[command]
    }

    /// Whether the command is on other keys than its own.
    func isChanged(_ command: AppCommand) -> Bool {
        keybindings[command] != Self.defaultKeys(of: command)
    }

    private static let defaults = Keybindings()
}
