//
//  ImagePasteHandler.swift
//  Hangar
//

import AppKit

/// Sends the images pasted into a tab to its machine, pastes what the reducer says,
/// hands ⌃V on, and ends a note once it was shown a while. A tab's upload is cancelled
/// when the tab lets go of its session.
final class ImagePasteHandler {
    /// How long a note stays over a tab's terminal once the tab is shown.
    static let usualNoteDuration = Duration.seconds(6)

    var onAction: (ImagePasteAction) -> Void = { _ in }

    private let connections: any RemoteConnecting
    private let paste: (String, WorkspaceTab.ID) -> Bool
    private let type: (String, WorkspaceTab.ID) -> Void
    private let pasteboard: NSPasteboard
    private let noteDuration: Duration

    /// The upload of each tab that sends images.
    private var uploads: [WorkspaceTab.ID: Task<Void, Never>] = [:]

    /// - Parameters:
    ///   - connections: What keeps an image on a machine, over its shared connection.
    ///   - paste: Pastes text into a tab's terminal, and says whether it had one.
    ///   - type: Types text into a tab's terminal, as keys would.
    ///   - pasteboard: Where a picture is read: the system's.
    ///   - noteDuration: How long a note stays once its tab is shown.
    init(
        connections: any RemoteConnecting,
        paste: @escaping (String, WorkspaceTab.ID) -> Bool,
        type: @escaping (String, WorkspaceTab.ID) -> Void,
        pasteboard: NSPasteboard = .general,
        noteDuration: Duration = usualNoteDuration
    ) {
        self.connections = connections
        self.paste = paste
        self.type = type
        self.pasteboard = pasteboard
        self.noteDuration = noteDuration
    }

    func execute(_ effect: ImagePasteEffect) {
        switch effect {
        case .stage(let tab, let trigger, let machine):
            stage(trigger, of: tab, on: machine)

        case .paste(let tab, let text, let machine):
            if !paste(text, tab) {
                onAction(.notPasted(tab, machine: machine))
            }

        case .passControlV(let tab):
            type("\u{16}", tab)

        case .beep:
            NSSound.beep()

        case .endNote(let tab, let number):
            Task { [noteDuration] in
                try? await Task.sleep(for: noteDuration)

                onAction(.noteEnded(tab, number: number))
            }
        }
    }

    /// Cancels the tab's upload: what it kept on the machine is removed, and nothing
    /// is said of it.
    func cancel(_ tab: WorkspaceTab.ID) {
        uploads.removeValue(forKey: tab)?.cancel()
    }

    /// The pasteboard's picture is read now, here on the main actor, as it is when the
    /// key is pressed; what takes time, making it PNG and reading files, is done by
    /// the connection away from it.
    private func stage(_ trigger: ImagePasteTrigger, of tab: WorkspaceTab.ID, on machine: RemoteMachine) {
        let images: [PastedImage]

        switch trigger {
        case .files(let paths):
            images = paths.map { .file(path: $0) }

        case .picture:
            guard let picture = pasteboard.picture else {
                onAction(.failed(tab, .unreadable(reason: String(localized: "the picture is not on the pasteboard any more"))))

                return
            }

            images = [picture]
        }

        uploads[tab] = Task {
            let result: Result<[String], ImageStagingError>

            do throws(ImageStagingError) {
                result = .success(try await connections.stage(images, on: machine))
            } catch {
                result = .failure(error)
            }

            guard !Task.isCancelled else {
                return
            }

            uploads[tab] = nil

            switch result {
            case .success(let paths): onAction(.staged(tab, paths: paths))
            case .failure(let error): onAction(.failed(tab, error))
            }
        }
    }
}
