//
//  ZuttoStore+Demo.swift
//  ZuttoEngine
//

internal import Foundation

extension ZuttoStore {
    /// The app's demo, for whoever has no machine at hand: the real store over two played machines, a Mac and a Linux
    /// machine, both connected, with a tab that needs the person. Everything a person can do with a machine of theirs
    /// works in it, an added machine too: it is connected at once, as there is none whose host key could be compared. A tab's shell answers a few commands, and its assistant a message.
    ///
    /// Unlike `preview(_:)` a Release build has it, and it stays as far from what is real: it is in memory alone,
    /// reads and writes no file and no keychain of the app's, contacts no machine, and is gone with the store. Each
    /// call makes a new one. `isDemo` is true of it, by which a screen says so: its key is of no use to any machine.
    ///
    /// The files of its messages are in the app's temporary folder and go with the store. An app that is ended in the
    /// demo leaves them there, so it calls `removeLeftoversOfDemos()` when it starts. The copies a screen makes before a
    /// file is attached are the screen's to remove.
    public static func demo() -> ZuttoStore {
        PlayedWorld.store(PreviewMachine.demo, storage: .ready, hasUsableKey: true, adding: .connects, isDemo: true)
    }

    /// Removes the files of this demo's messages, as it is left. In any other store it does nothing: what the person
    /// wrote and did not send has its files there.
    public func removeFilesOfTheDemo() {
        if isDemo {
            try? FileManager.default.removeItem(at: messages.files.folder)
        }
    }

    /// Removes the files of the messages an earlier run's demo left. For the app's start, before there is a demo.
    public static func removeLeftoversOfDemos() {
        try? FileManager.default.removeItem(at: MessageFiles.madeUp)
    }
}
