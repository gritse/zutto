//
//  KeptHandler.swift
//  ZuttoEngine
//

internal import Foundation
internal import os
internal import ZuttoSSH

/// Carries out what keeping the machines and this phone's key asks for, in the files
/// and the keychain, and reports the answers as actions. It also holds what cannot be
/// in the state: the key as something that logs in.
///
/// The files are read and written at once, before `execute` returns: they are small,
/// a list that was read is there for the first screen, and a change that is shown is
/// written, or said not to be, when the store's function returns. The keychain and
/// the chip block whoever asks them, so they are asked away from the main actor, one
/// thing after the other, and their answers come later.
final class KeptHandler {
    /// Receives an answer, as the action that tells the store.
    var onAction: (MachinesAction) -> Void = { _ in }

    /// Called when the list of machines was moved out of the way, before what is there now is
    /// read.
    var onMachinesSetAside: () -> Void = {}

    /// What logs in with this phone's key, once there is one.
    private(set) var signer: SSHSigner?

    private let files: any KeptFiling
    private let keychain: any KeychainKeeping
    private let keys: any PhoneKeyMaking
    private let makeID: () -> UUID
    private let today: () -> Date
    private let timeZone: TimeZone
    private let deviceName: String

    /// What was asked of the keychain last. The next thing waits for it.
    private var keychainWork: Task<Void, Never>?

    /// Whether the handler was stopped: nothing that waited for the keychain is done.
    private var isStopped = false

    /// - Parameters:
    ///   - files: Where the two files are.
    ///   - keychain: Where the key and the installation's id are.
    ///   - keys: What makes a key and logs in with one.
    ///   - makeID: Makes the installation's id.
    ///   - today: The moment a new key is made, whose day it is named after.
    ///   - timeZone: Where the phone is, which says what day that is.
    ///   - deviceName: What this phone is called, which a new key is named after too.
    ///   - signer: What logs in with the key the keychain keeps, where that is known
    ///     before the keychain is asked, as of a keychain that is played; else `nil`,
    ///     and the keychain says.
    init(
        files: any KeptFiling,
        keychain: any KeychainKeeping,
        keys: any PhoneKeyMaking,
        makeID: @escaping () -> UUID,
        today: @escaping () -> Date,
        timeZone: TimeZone,
        deviceName: String,
        signer: SSHSigner? = nil
    ) {
        self.files = files
        self.keychain = keychain
        self.keys = keys
        self.makeID = makeID
        self.today = today
        self.timeZone = timeZone
        self.deviceName = deviceName
        self.signer = signer
    }

    func execute(_ effect: MachinesEffect) {
        switch effect {
        case .readFiles:
            readFiles()

        case .write(let contents):
            write(contents)

        case .setAside(let files):
            setAside(files)

        case .readKey:
            afterWhatIsUnderWay { handler in
                handler.report(.keyRead(await handler.readKey()))
            }

        case .makeKey:
            afterWhatIsUnderWay { handler in
                handler.report(.keyMade(await handler.makeKey()))
            }

        case .readInstallation:
            afterWhatIsUnderWay { handler in
                handler.report(.installationRead(await handler.readInstallation()))
            }

        case .makeInstallation:
            afterWhatIsUnderWay { handler in
                handler.report(.installationMade(await handler.makeInstallation()))
            }

        // Nothing is kept of it, so nothing is asked of the keychain.
        case .nameThisRun:
            report(.runNamed(makeID().uuidString))
        }
    }

    /// Lets go of everything that waits for the keychain, as the store goes. What is
    /// asked of the keychain right now is still answered, and reaches nobody.
    func stop() {
        isStopped = true
        keychainWork = nil
    }

    /// Reports what the keychain answered, unless the handler was stopped meanwhile.
    private func report(_ action: MachinesAction) {
        guard !isStopped else {
            return
        }

        onAction(action)
    }

    /// Returns once nothing is asked of the keychain any more, also not by what an
    /// answer led to. For tests, which have nothing else to wait for.
    func whenQuiet() async {
        while let work = keychainWork {
            await work.value

            if work == keychainWork {
                return
            }
        }
    }

    /// Does something with the keychain once everything asked of it before is done, in
    /// the order it was asked.
    private func afterWhatIsUnderWay(_ work: @escaping (KeptHandler) async -> Void) {
        keychainWork = Task { [previous = keychainWork] in
            await previous?.value

            guard !self.isStopped else {
                return
            }

            await work(self)
        }
    }

    // MARK: The files

    private func readFiles() {
        let machines = read(.machines, as: MachinesFile.self, \.records)
        let hosts = read(.knownHosts, as: KnownHostsFile.self, \.known)

        onAction(.filesRead(machines: machines, hosts: hosts))
    }

    /// Reads one file down to what it lists. A file that reads as JSON of this format
    /// and lists what this app cannot have written is as unreadable as a broken one.
    private func read<File: Decodable & Equatable & Sendable, Value: Equatable & Sendable>(_ file: KeptFile, as: File.Type, _ contents: (File) -> Value?) -> Kept<Value> {
        let data: Data?

        do {
            data = try files.read(file)
        } catch {
            EngineLog.kept.error("\(file.name, privacy: .public) was not handed out: \(Self.words(of: error), privacy: .public)")

            return .closed
        }

        guard let data else {
            return .missing
        }

        switch KeptFormat.reading(data, as: File.self) {
        case .found(let read):
            if let value = contents(read) {
                return .found(value)
            }

            EngineLog.kept.error("\(file.name, privacy: .public) lists what this app does not write, and is left as it is")

            return .unreadable(isFromANewerApp: false)

        case .unreadable(let isFromANewerApp):
            EngineLog.kept.error("\(file.name, privacy: .public) cannot be read, and is left as it is (from a newer app: \(isFromANewerApp, privacy: .public))")

            return .unreadable(isFromANewerApp: isFromANewerApp)

        case .missing:
            return .missing

        case .closed:
            return .closed
        }
    }

    private func write(_ contents: KeptContents) {
        do {
            let data = switch contents {
            case .machines(let records): try KeptFormat.bytes(of: MachinesFile(records))
            case .knownHosts(let hosts): try KeptFormat.bytes(of: KnownHostsFile(hosts))
            }

            try files.write(data, to: contents.file)
        } catch {
            EngineLog.kept.error("\(contents.file.name, privacy: .public) was not written: \(Self.words(of: error), privacy: .public)")
            onAction(.wrote(contents.file, succeeded: false))

            return
        }

        onAction(.wrote(contents.file, succeeded: true))
    }

    /// Moves the files out of the way and reads both again. One that could not be
    /// moved is read as it was, and the list stays unreadable.
    private func setAside(_ aside: [KeptFile]) {
        for file in aside {
            do {
                try files.setAside(file)
                EngineLog.kept.notice("\(file.name, privacy: .public) was set aside")

                if file == .machines {
                    onMachinesSetAside()
                }
            } catch {
                EngineLog.kept.error("\(file.name, privacy: .public) was not set aside: \(Self.words(of: error), privacy: .public)")
            }
        }

        readFiles()
    }

    // MARK: The key

    /// Asks the keychain for the key: its line when it can log in. What is kept and is
    /// no key this phone can use is `unreadable`, and is left where it is until the
    /// person asks for another.
    private func readKey() async -> Kept<String> {
        switch await keychain.read(.phoneKey) {
        case .found(let data):
            guard case .found(let kept) = KeptFormat.reading(data, as: KeptKey.self),
                  let signer = await keys.signer(of: kept.kind, key: kept.key),
                  kept.public.hasPrefix(signer.publicKey + " ") else {
                self.signer = nil
                EngineLog.kept.error("The key that is kept is none this phone can use")

                return .unreadable(isFromANewerApp: false)
            }

            self.signer = signer

            return .found(kept.public)

        case .missing:
            return .missing

        case .closed, .unreadable:
            return .closed
        }
    }

    /// Makes a key and keeps it, in place of any that is there.
    ///
    /// - Returns: Its line; `closed` when none could be made or kept now, as on a
    ///   phone that was locked meanwhile; `unreadable` when this phone makes no key at
    ///   all. In both the key before, if there was one, is still kept, and is not
    ///   used until it is read again.
    private func makeKey() async -> Kept<String> {
        signer = nil

        let kind: KeptKey.Kind
        let key: Data

        switch await keys.make() {
        case .made(let madeKind, let madeKey):
            kind = madeKind
            key = madeKey

        case .notNow:
            EngineLog.kept.notice("No key could be made now")

            return .closed

        case .never:
            EngineLog.kept.error("This device makes no key")

            return .unreadable(isFromANewerApp: false)
        }

        guard let signer = await keys.signer(of: kind, key: key) else {
            EngineLog.kept.error("The key that was made cannot be used")

            return .unreadable(isFromANewerApp: false)
        }

        let kept = KeptKey(kind: kind, key: key, public: signer.publicKey + " " + comment())

        guard let data = try? KeptFormat.bytes(of: kept), await keychain.write(data, as: .phoneKey) else {
            return .closed
        }

        self.signer = signer
        EngineLog.kept.notice("A key was made for this phone")

        return .found(kept.public)
    }

    /// What a new key is called on a machine, at the end of its line: this phone's
    /// name and the day, the phone's own, as one line of plain text.
    private func comment() -> String {
        let name = deviceName.filter { !$0.isNewline && $0.unicodeScalars.allSatisfy { !$0.properties.isDefaultIgnorableCodePoint && $0.properties.generalCategory != .control } }
        let day = today().formatted(Date.ISO8601FormatStyle(timeZone: timeZone).year().month().day())

        return "Zutto on \(name.isEmpty ? "iPhone" : String(name.prefix(64))), \(day)"
    }

    // MARK: The installation's id

    private func readInstallation() async -> Kept<String> {
        switch await keychain.read(.installation) {
        case .found(let data):
            switch KeptFormat.reading(data, as: KeptInstallation.self) {
            case .found(let kept): .found(kept.id)
            case .unreadable(let isFromANewerApp): .unreadable(isFromANewerApp: isFromANewerApp)
            case .missing, .closed: .closed
            }

        case .missing:
            .missing

        case .closed, .unreadable:
            .closed
        }
    }

    private func makeInstallation() async -> String? {
        let id = makeID().uuidString

        guard let data = try? KeptFormat.bytes(of: KeptInstallation(id: id)), await keychain.write(data, as: .installation) else {
            return nil
        }

        return id
    }

    /// An error as the log may have it: where it is from and its number, and none of
    /// its own words, which name files.
    private static func words(of error: any Error) -> String {
        let error = error as NSError

        return "\(error.domain) \(error.code)"
    }
}
