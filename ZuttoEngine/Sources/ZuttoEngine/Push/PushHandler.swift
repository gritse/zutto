//
//  PushHandler.swift
//  ZuttoEngine
//

internal import Foundation
internal import os
internal import ZuttoClient
internal import ZuttoPush

/// Carries out what telling this phone of its machines asks for: in the file and the
/// keychain, at the server, and of the system. Every answer is an action.
///
/// The file is read and written at once. The keychain is asked away from the main actor, one
/// thing after the other, as `KeptHandler` does.
final class PushHandler {
    var onAction: (PushAction) -> Void = { _ in }

    private let files: any KeptFiling
    private let keychain: any KeychainKeeping
    private let server: any PushServing
    private let notifications: any NotificationAsking
    private let tokens: any PushTokenAsking
    private let timing: any RetryTiming
    private let now: () -> Date

    /// What was asked of the keychain last. The next thing waits for it.
    private var keychainWork: Task<Void, Never>?

    /// The wait before the next request, and those before a registration is ended again.
    private var wait: Task<Void, Never>?
    private var waitsToEndAgain: [UUID: Task<Void, Never>] = [:]
    private var tokenWait: Task<Void, Never>?
    private var waitToSpeak: Task<Void, Never>?
    private var waitForALook: Task<Void, Never>?
    private var waitsForTests: [Machine.ID: Task<Void, Never>] = [:]

    private var isStopped = false

    init(
        files: any KeptFiling,
        keychain: any KeychainKeeping,
        server: any PushServing,
        notifications: any NotificationAsking,
        tokens: any PushTokenAsking,
        timing: any RetryTiming,
        now: @escaping () -> Date
    ) {
        self.files = files
        self.keychain = keychain
        self.server = server
        self.notifications = notifications
        self.tokens = tokens
        self.timing = timing
        self.now = now
    }

    /// Apple answered with the app's token, or with none.
    func took(token: Data?) {
        report(.token(token.map(Self.hex(of:))))
    }

    func execute(_ effect: PushEffect) {
        switch effect {
        case .readFile:
            report(.fileRead(readFile()))

        case .writeFile(let file):
            report(.fileWritten(succeeded: write(file)))

        case .readKeys:
            afterWhatIsUnderWay { handler in
                handler.report(.keysRead(await handler.readKeys()))
            }

        case .writeKeys(let shared):
            afterWhatIsUnderWay { handler in
                guard let data = try? KeptFormat.bytes(of: shared) else {
                    return handler.report(.keysWritten(succeeded: false))
                }

                handler.report(.keysWritten(succeeded: await handler.keychain.write(data, as: .push)))
            }

        case .make(let making):
            report(.made(Self.make(making)))

        case .askPermission:
            ask { [notifications] in await notifications.ask() }

        case .lookAtPermission:
            ask { [notifications] in await notifications.permission() }

        case .askForToken:
            tokens.askForToken()

        case .giveUpToken:
            tokens.giveUpToken()

        case .takeNoticesAway:
            notifications.takeAllAway()

        case .count(let numbers):
            afterWhatIsUnderWay { await $0.count(numbers) }

        case .waitForToken(let number, let time):
            tokenWait?.cancel()
            tokenWait = after(time, .tokenWaited(number))

        case .waitToSpeak(let number, let time):
            waitToSpeak?.cancel()
            waitToSpeak = after(time, .speak(number))

        case .waitForALook(let number, let time):
            waitForALook?.cancel()
            waitForALook = after(time, .looked(number))

        case .noteTold(let phone, let mark, let rules):
            report(.told(phone: phone, mark: mark, rules: rules, at: milliseconds))

        case .waitForTest(let machine, let number, let time):
            waitsForTests[machine]?.cancel()
            waitsForTests[machine] = after(time, .testOver(machine, number: number))

        case .noteUnknownAddress(let machine, let at):
            report(.unknownAddress(machine, at: at, now: timing.now))

        case .takeNoticeAway(let name):
            notifications.takeAway(name)

        case .register(let registration, let device):
            ask(theServer: { await $0.register(registration, as: device) })

        case .end(let device):
            ask(theServer: { await $0.end(device) })

        case .wait(let number, let time):
            wait?.cancel()
            wait = after(time, .waited(number))

        case .waitToEndAgain(let device, let time):
            waitsToEndAgain[device]?.cancel()
            waitsToEndAgain[device] = after(time, .endAgain(device))
        }
    }

    /// Lets go of everything that waits, as the store goes. What is asked right now is still
    /// answered, and reaches nobody.
    func stop() {
        isStopped = true
        keychainWork = nil
        wait?.cancel()
        tokenWait?.cancel()
        waitToSpeak?.cancel()
        waitForALook?.cancel()
        waitsToEndAgain.values.forEach { $0.cancel() }
        waitsForTests.values.forEach { $0.cancel() }
    }

    /// Returns once nothing is asked of the keychain any more, also not by what an answer
    /// led to. For tests.
    func whenQuiet() async {
        while let work = keychainWork {
            await work.value

            if work == keychainWork {
                return
            }
        }
    }

    private func report(_ action: PushAction) {
        guard !isStopped else {
            return
        }

        onAction(action)
    }

    /// The time by the phone's clock, in milliseconds since 1970.
    private var milliseconds: Int {
        Int(now().timeIntervalSince1970 * 1_000)
    }

    private func afterWhatIsUnderWay(_ work: @escaping (PushHandler) async -> Void) {
        keychainWork = Task { [previous = keychainWork] in
            await previous?.value

            guard !self.isStopped else {
                return
            }

            await work(self)
        }
    }

    private func ask(_ permission: @escaping () async -> PushPermission) {
        Task { [weak self] in
            let permission = await permission()

            if let self {
                report(.permission(permission, at: milliseconds))
            }
        }
    }

    private func ask(theServer request: @escaping (any PushServing) async -> PushServerAnswer) {
        Task { [weak self, server] in
            let answer = await request(server)

            if let self {
                report(.answered(answer, at: milliseconds))
            }
        }
    }

    private func after(_ time: Duration, _ action: PushAction) -> Task<Void, Never> {
        Task { [weak self, timing] in
            do {
                try await timing.sleep(for: time)
            } catch {
                return
            }

            self?.report(action)
        }
    }

    // MARK: What is kept

    private func readFile() -> Kept<PushFile> {
        do {
            guard let data = try files.readPush() else {
                return .missing
            }

            return noted(KeptFormat.reading(data, as: PushFile.self), "push.json")
        } catch {
            log("handed out", error)

            return .closed
        }
    }

    private func write(_ file: PushFile) -> Bool {
        do {
            try files.writePush(KeptFormat.bytes(of: file))

            return true
        } catch {
            log("written", error)

            return false
        }
    }

    private func readKeys() async -> Kept<PushShared> {
        switch await keychain.read(.push) {
        case .found(let data): noted(KeptFormat.reading(data, as: PushShared.self), "What app and extension share")
        case .missing: .missing
        case .closed, .unreadable: .closed
        }
    }

    /// Brings what the app knows into the numbers that the extension writes too, and has the
    /// icon show the sum. They are read each time, as a message may have come since.
    private func count(_ numbers: PushNumbers) async {
        let kept = await keychain.read(.waiting)

        // Not handed out, nothing is known of the machines the app does not see now: the
        // number stays. And nobody who never turned this on has a number to take away.
        guard kept != .closed, kept != .missing || !numbers.phones.isEmpty else {
            return
        }

        let before = PushWaiting(reading: kept.found)
        var waiting = before

        waiting.take(numbers.known, among: numbers.phones, now: milliseconds)

        if waiting != before, let data = waiting.bytes {
            _ = await keychain.write(data, as: .waiting)
        }

        if !isStopped {
            notifications.show(number: waiting.sum(among: numbers.phones))
        }
    }

    private func noted<Value>(_ read: Kept<Value>, _ what: String) -> Kept<Value> {
        if case .unreadable(let isFromANewerApp) = read {
            EngineLog.push.error("\(what, privacy: .public) cannot be read (from a newer app: \(isFromANewerApp, privacy: .public))")
        }

        return read
    }

    private func log(_ what: String, _ error: any Error) {
        let error = error as NSError

        EngineLog.push.error("push.json was not \(what, privacy: .public): \(error.domain, privacy: .public) \(error.code, privacy: .public)")
    }

    // MARK: What is random

    private static func make(_ making: PushMaking) -> PushMade {
        PushMade(making, device: { PushShared.Device(id: UUID(), secret: .random()) }, address: PushSecret.random, keys: PushKeys.init)
    }

    private static func hex(of token: Data) -> String {
        token.map { String(format: "%02x", $0) }.joined()
    }
}
