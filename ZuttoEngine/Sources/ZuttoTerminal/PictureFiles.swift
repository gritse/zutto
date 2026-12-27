//
//  PictureFiles.swift
//  ZuttoTerminal
//

#if os(iOS)

internal import CryptoKit
internal import OSLog
internal import UIKit
internal import ZuttoEngine

/// The terminals' pictures on disk, a file for each tab, read and written away from the main actor and one after
/// the other. The files are locked with the phone, as a picture has whatever a terminal showed, and are in a folder
/// of the system's for caches: it is in no backup, and the system may empty it, which costs a picture and nothing
/// more.
actor PictureFiles {
    /// How many files stay: the ones taken last.
    static let limit = 100

    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Zutto", category: "pictures")

    private let folder: URL

    init(folder: URL) {
        self.folder = folder
    }

    func read(_ tab: WorkspaceTab.ID) -> UIImage? {
        guard let data = try? Data(contentsOf: file(of: tab)) else {
            return nil
        }

        return UIImage(data: data, scale: TerminalPictures.scale)?.preparingForDisplay()
    }

    func write(_ picture: UIImage, of tab: WorkspaceTab.ID) {
        guard let data = picture.pngData() else {
            return
        }

        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try data.write(to: file(of: tab), options: [.atomic, .completeFileProtection])
        } catch {
            Self.log.error("a terminal's picture was not written: \((error as NSError).domain, privacy: .public) \((error as NSError).code)")
        }
    }

    /// Removes the pictures of the tabs that are gone, and the oldest of too many.
    ///
    /// - Parameter tabs: The tabs of each machine there is; `nil` for a machine whose tabs are not known now, which
    ///   keeps its pictures.
    func tidy(keeping tabs: [Machine.ID: Set<WorkspaceTab.ID>?]) {
        let machines = Dictionary(uniqueKeysWithValues: tabs.map { machine, tabs in
            (Self.name(of: machine), tabs.map { Set($0.map(Self.name)) })
        })

        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        var kept: [URL] = []

        for file in files {
            let name = file.deletingPathExtension().lastPathComponent
            let machine = String(name.prefix { $0 != "-" })

            if let known = machines[machine], known?.contains(name) != false {
                kept.append(file)
            } else {
                try? FileManager.default.removeItem(at: file)
            }
        }

        let newestFirst = kept.sorted { Self.date(of: $0) > Self.date(of: $1) }

        for file in newestFirst.dropFirst(Self.limit) {
            try? FileManager.default.removeItem(at: file)
        }
    }

    private func file(of tab: WorkspaceTab.ID) -> URL {
        folder.appending(path: Self.name(of: tab) + ".png")
    }

    /// Hashes, as an id has a machine's own text in it: the machine's, so that its files are found without its tabs,
    /// and the tab's.
    private static func name(of tab: WorkspaceTab.ID) -> String {
        name(of: tab.machine) + "-" + hash(tab.rawValue)
    }

    private static func name(of machine: Machine.ID) -> String {
        hash(machine.rawValue)
    }

    private static func hash(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).prefix(16).map { String(format: "%02x", $0) }.joined()
    }

    private static func date(of file: URL) -> Date {
        (try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
    }
}

#endif
