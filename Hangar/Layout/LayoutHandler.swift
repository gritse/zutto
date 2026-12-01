//
//  LayoutHandler.swift
//  Hangar
//

import os

/// Carries out what keeping the layout asks for: reads it, saves it, waits before a
/// save, and finds out where the shells are. It reports the answers as actions.
final class LayoutHandler {
    /// Receives an answer, as the action that tells the layout.
    var onAction: (LayoutAction) -> Void = { _ in }

    private let store: any LayoutStoring
    private let saves: any LayoutSaveScheduling
    private let currentDirectory: (WorkspaceTab.ID) -> String?
    private let logger = Logger(subsystem: "com.secfolder.Hangar", category: "Layout")

    /// - Parameters:
    ///   - store: Where the layout is kept between launches.
    ///   - saves: What decides when a layout that changed is saved.
    ///   - currentDirectory: The directory a tab's shell is in, or `nil` when that is
    ///     not known.
    init(
        store: any LayoutStoring,
        saves: any LayoutSaveScheduling,
        currentDirectory: @escaping (WorkspaceTab.ID) -> String?
    ) {
        self.store = store
        self.saves = saves
        self.currentDirectory = currentDirectory
    }

    func execute(_ effect: LayoutEffect) {
        switch effect {
        case .load:
            load()

        case .scheduleSave:
            saves.schedule { [weak self] in
                self?.onAction(.saveDue)
            }

        case .cancelSave:
            saves.cancel()

        case .checkDirectories(let tabs):
            onAction(.directoriesChecked(directories(of: tabs)))

        case .save(let layout):
            save(layout)
        }
    }

    private func load() {
        do {
            let layout = try store.load()

            onAction(.loaded(layout))
        } catch {
            logger.error("\(error.message, privacy: .public)")

            // A layout that must be left alone stops the saving. A damaged one was
            // moved out of the way, so the window starts a new one and saves it.
            if case .inaccessible = error {
                onAction(.leftAlone(message: error.message))
            } else {
                onAction(.loadFailed(message: error.message))
            }
        }
    }

    private func save(_ layout: SavedLayout) {
        do {
            try store.save(layout)

            onAction(.saved)
        } catch {
            logger.error("\(error.message, privacy: .public)")
            onAction(.saveFailed(message: error.message))
        }
    }

    /// Where the shell of each tab is, for the tabs whose shell can tell.
    private func directories(of tabs: [WorkspaceTab.ID]) -> [WorkspaceTab.ID: String] {
        var directories: [WorkspaceTab.ID: String] = [:]

        for tab in tabs {
            directories[tab] = currentDirectory(tab)
        }

        return directories
    }
}
