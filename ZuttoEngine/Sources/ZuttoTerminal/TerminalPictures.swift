//
//  TerminalPictures.swift
//  ZuttoTerminal
//

#if os(iOS)

public import Foundation
public import Observation
public import SwiftUI
internal import UIKit
public import ZuttoEngine

/// The last picture of each tab whose terminal was on screen, for a screen that shows several tabs at once: a tab
/// that is not on screen is not attached and has nothing to draw. A `TerminalSurface` that is handed this takes
/// one as it goes out of sight and as the app is left; a screen that covers a surface or hands it another terminal
/// has one taken first.
///
/// With a folder they are kept there too and outlive the app (`PictureFiles`), one of them read when it is asked
/// for with `load`; without one they are in memory alone. A few are in memory at any time.
@MainActor @Observable
public final class TerminalPictures {
    /// Where an app keeps them: a folder for caches, which is in no backup.
    public static let folder = URL.cachesDirectory.appending(path: "TerminalPictures", directoryHint: .isDirectory)

    /// How many are in memory: each takes a few megabytes.
    static let limit = 16

    /// Pixels for a point: enough for a picture that is shown small, and grows only for a moment.
    nonisolated static let scale: CGFloat = 1.5

    private var pictures: [WorkspaceTab.ID: UIImage] = [:]

    /// The tabs that have one in memory, the one that was asked for last at the end.
    private var order: [WorkspaceTab.ID] = []

    private let files: PictureFiles?

    /// - Parameter folder: Where they are kept between two runs; `nil`: nowhere.
    public init(folder: URL? = nil) {
        files = folder.map(PictureFiles.init)
    }

    /// What a tab's terminal showed when it was seen last, in the shape it had; `nil` when it was not seen yet, or
    /// its picture is on disk and was not loaded.
    public subscript(tab: WorkspaceTab.ID) -> Image? {
        pictures[tab].map(Image.init(uiImage:))
    }

    /// Takes the picture of a terminal that is on screen now. Without one there, the picture of before stays.
    public func take(of terminal: TabTerminal) {
        guard let drawn = Surfaces.controller(showing: terminal)?.drawTerminal(scale: Self.scale) else {
            return
        }

        keep(drawn, of: terminal.id)
    }

    /// Reads a tab's picture from disk, unless it is in memory. Whoever shows a picture asks for it, so the ones that
    /// were not asked for the longest are let go first.
    public func load(_ tab: WorkspaceTab.ID) async {
        guard pictures[tab] == nil else {
            use(tab)

            return
        }

        guard let read = await files?.read(tab), pictures[tab] == nil else {
            return
        }

        hold(read, of: tab)
    }

    /// Lets go of the pictures in memory, where they are kept on disk too: for an app that is left.
    public func letGoOfMemory() {
        if files != nil {
            pictures = [:]
        }
    }

    /// Reads what was let go of from disk again, first what was asked for last: those are in sight.
    public func loadAgain() async {
        for tab in order.reversed() where pictures[tab] == nil {
            if let read = await files?.read(tab), pictures[tab] == nil, order.contains(tab) {
                pictures[tab] = read
            }
        }
    }

    /// Removes the pictures of tabs and machines that are gone. A machine whose list is not known, or only from
    /// before, keeps all of its.
    public func tidy(for machines: [Machine]) async {
        let tabs = machines.map { machine in
            (machine.id, machine.isListFromBefore ? nil : machine.workspaces.map { Set($0.flatMap(\.tabs).map(\.id)) })
        }

        await files?.tidy(keeping: Dictionary(uniqueKeysWithValues: tabs))
    }

    /// Keeps a picture in memory and on disk. The task is done when it was written.
    @discardableResult
    func keep(_ picture: UIImage, of tab: WorkspaceTab.ID) -> Task<Void, Never> {
        hold(picture, of: tab)

        return Task { [files] in
            await files?.write(picture, of: tab)
        }
    }

    private func hold(_ picture: UIImage, of tab: WorkspaceTab.ID) {
        pictures[tab] = picture
        use(tab)

        while order.count > Self.limit {
            pictures[order.removeFirst()] = nil
        }
    }

    private func use(_ tab: WorkspaceTab.ID) {
        order.removeAll { $0 == tab }
        order.append(tab)
    }
}

#endif
