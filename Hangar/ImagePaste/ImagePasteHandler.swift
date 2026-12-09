//
//  ImagePasteHandler.swift
//  Hangar
//

/// Sends the images pasted into a tab to its machine, pastes what the reducer says,
/// and ends a note once it was shown a while.
final class ImagePasteHandler {
    /// How long a note stays over a tab's terminal.
    static let usualNoteDuration = Duration.seconds(6)

    var onAction: (ImagePasteAction) -> Void = { _ in }

    private let connections: any RemoteConnecting
    private let paste: (String, WorkspaceTab.ID) -> Void
    private let noteDuration: Duration

    /// - Parameters:
    ///   - connections: What keeps an image on a machine, over its shared connection.
    ///   - paste: Pastes text into a tab's terminal.
    ///   - noteDuration: How long a note stays.
    init(connections: any RemoteConnecting, paste: @escaping (String, WorkspaceTab.ID) -> Void, noteDuration: Duration = usualNoteDuration) {
        self.connections = connections
        self.paste = paste
        self.noteDuration = noteDuration
    }

    func execute(_ effect: ImagePasteEffect) {
        switch effect {
        case .stage(let tab, let images, let machine):
            Task {
                await stage(images, of: tab, on: machine)
            }

        case .paste(let tab, let text):
            paste(text, tab)

        case .endNote(let tab, let number):
            Task { [noteDuration] in
                try? await Task.sleep(for: noteDuration)

                onAction(.noteEnded(tab, number: number))
            }
        }
    }

    private func stage(_ images: [PastedImage], of tab: WorkspaceTab.ID, on machine: RemoteMachine) async {
        var paths: [String] = []

        for image in images {
            do {
                paths.append(try await connections.stage(image, on: machine))
            } catch {
                onAction(.failed(tab, error))

                return
            }
        }

        onAction(.staged(tab, paths: paths))
    }
}
