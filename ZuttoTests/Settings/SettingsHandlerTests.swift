//
//  SettingsHandlerTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoRelayTestSupport

/// Writing the config for the settings window, and waiting for a pause before it.
@MainActor
struct SettingsHandlerTests {
    private static let edits = [ConfigEdit.set(key: "font-size", value: "14")]

    private func makeHandler(_ loader: FixedConfigLoader, pause: Duration? = nil, onAction: @escaping (SettingsAction) -> Void) -> SettingsHandler {
        let handler = SettingsHandler(loader: loader, pause: pause)

        handler.onAction = onAction

        return handler
    }

    @Test func writeChangesTheConfigAndSaysSo() {
        let loader = FixedConfigLoader()
        var actions: [SettingsAction] = []

        makeHandler(loader) { actions.append($0) }.execute(.write(Self.edits))

        #expect(loader.edits == [Self.edits])
        #expect(actions == [.written])
    }

    @Test func writeThatFailsSaysWhy() {
        let loader = FixedConfigLoader()
        var actions: [SettingsAction] = []

        loader.editError = .unreadable(reason: "No permission")
        makeHandler(loader) { actions.append($0) }.execute(.write(Self.edits))

        #expect(loader.edits.isEmpty)
        #expect(actions == [.writeFailed(message: ConfigFileError.unreadable(reason: "No permission").message)])
    }

    @Test func withoutAWaitThePauseIsOverAtOnce() {
        var actions: [SettingsAction] = []

        makeHandler(FixedConfigLoader()) { actions.append($0) }.execute(.writeAfterPause)

        #expect(actions == [.pauseEnded])
    }

    @Test func manyStepsAreOnePause() async {
        var actions: [SettingsAction] = []
        let handler = makeHandler(FixedConfigLoader(), pause: .milliseconds(50)) { actions.append($0) }

        for _ in 0..<20 {
            handler.execute(.writeAfterPause)
        }

        #expect(actions.isEmpty)
        await waitUntil { !actions.isEmpty }
        #expect(actions == [.pauseEnded])
    }

    @Test func pauseThatIsCancelledNeverEnds() async throws {
        var actions: [SettingsAction] = []
        let handler = makeHandler(FixedConfigLoader(), pause: .milliseconds(10)) { actions.append($0) }

        handler.execute(.writeAfterPause)
        handler.execute(.cancelPause)
        try await Task.sleep(for: .milliseconds(200))

        #expect(actions.isEmpty)
    }
}
