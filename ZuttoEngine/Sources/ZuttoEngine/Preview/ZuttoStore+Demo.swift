//
//  ZuttoStore+Demo.swift
//  ZuttoEngine
//

extension ZuttoStore {
    /// The app's demo, for whoever has no machine at hand: the real store over two played machines, a Mac and a Linux
    /// machine, both connected, with a tab that needs the person. Everything a person can do with a machine of theirs
    /// works in it, an added machine too. A tab's shell answers a few commands, and its assistant a message.
    ///
    /// Unlike `preview(_:)` a Release build has it, and it stays as far from what is real: it is in memory alone,
    /// reads and writes no file and no keychain of the app's, contacts no machine, and is gone with the store. Each
    /// call makes a new one. `isDemo` is true of it, by which a screen says so: its key is of no use to any machine.
    ///
    /// What is attached to a message is copied by the screen and not by the store, and is the screen's to remove.
    public static func demo() -> ZuttoStore {
        PlayedWorld.store(PreviewMachine.demo, storage: .ready, hasUsableKey: true, adding: .asksForHostKey, isDemo: true)
    }
}
