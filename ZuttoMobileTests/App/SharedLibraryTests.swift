//
//  SharedLibraryTests.swift
//  ZuttoMobileTests
//

import SwiftTerm
import Testing
import UIKit
import ZuttoClient
import ZuttoProtocol

/// What the app is handed by the shared library for its way to a machine, for leaving
/// and coming back, and for its terminal view, used as the app's own files will use
/// it: this file imports the library plainly, so every declaration it names is one the
/// app can reach. What each of them does is tested where the library's tests are, in
/// the Mac app's.
@MainActor
struct SharedLibraryTests {
    /// A machine as the app names it to the library: by an id of its own.
    private static let machine = CatalogMachine.machine("5B1D2C3E-4F5A-4B6C-8D7E-9F0A1B2C3D4E")

    /// A way to a machine that answers what a test says, and keeps the lines it was
    /// handed to run.
    @MainActor
    private final class Way: MachineConnection {
        var answer: SessionLaunchError?
        var lines: [String] = []

        func whenOpen() async -> SessionLaunchError? {
            answer
        }

        func run(_ command: AgentCommand) async throws(SessionLaunchError) -> any MachineProgram {
            lines.append(command.line)

            throw .sessionsRefused
        }

        func doubt() {}
    }

    /// A terminal view of the app's, with nothing behind it.
    private final class View: TerminalView, SessionTerminal {
        var onInput: (ArraySlice<UInt8>) -> Void = { _ in }
        var onResize: () -> Void = {}
        var onRestyle: () -> Void = {}
        var refusesTyping = false

        var windowColors: WindowColors? {
            nil
        }
    }

    private func channel(over way: Way, kind: RemoteMachineKind) -> RemoteAgentChannel {
        RemoteAgentChannel(name: "5B1D2C3E", kind: kind, connection: way, build: .debug)
    }

    /// An SSH library is handed one line to run: the app reads it off the command.
    @Test func theAgentsCommandIsReadAsOneLine() async {
        let way = Way()

        _ = try? await channel(over: way, kind: .mac).connect()

        #expect(way.lines == [#""$HOME/Library/Application Support/Zutto.debug/bin/zutto-session" connect"#])
    }

    /// The app's way says that it waits for the person, the channel hands that on,
    /// and the reducer tries nothing until the person does.
    @Test func aWayThatWaitsForThePersonIsTriedByThePersonAlone() async {
        let way = Way()
        var thrown: CatalogTrouble?

        way.answer = .needsThePerson(reason: "unknownHostKey")

        do {
            _ = try await channel(over: way, kind: .linux).connect()
        } catch {
            thrown = error
        }

        #expect(thrown == .needsThePerson("unknownHostKey"))
        #expect(way.lines == [])

        var catalog = CatalogState(zutto: "a phone")

        #expect(beginCatalog(of: Self.machine, in: &catalog) == [.connect(Self.machine)])
        #expect(catalogReduce(catalog: &catalog, action: .unreachable(Self.machine, .needsThePerson("unknownHostKey"))).effects == [])
        #expect(catalog.machines[Self.machine]?.phase == .unreachable(.needsThePerson("unknownHostKey")))
        #expect(catalogReduce(catalog: &catalog, action: .retryDue(Self.machine)).effects == [])
        #expect(catalogReduce(catalog: &catalog, action: .retry(Self.machine)).effects == [.connect(Self.machine)])
    }

    /// Leaving ends the connection to a machine's agent, and only the return makes
    /// it again, once.
    @Test func aMachineIsLeftAndReturnedTo() {
        var catalog = CatalogState(zutto: "a phone")

        _ = beginCatalog(of: Self.machine, in: &catalog)

        #expect(catalogReduce(catalog: &catalog, action: .returned(Self.machine)).effects == [])
        #expect(catalogReduce(catalog: &catalog, action: .left(Self.machine)).effects == [.disconnect(Self.machine)])
        #expect(catalogReduce(catalog: &catalog, action: .retry(Self.machine)).effects == [])
        #expect(catalogReduce(catalog: &catalog, action: .returned(Self.machine)).effects == [.connect(Self.machine)])
        #expect(catalogReduce(catalog: &catalog, action: .returned(Self.machine)).effects == [])
    }

    /// A view that was laid out says its size, for the app to tell the session
    /// before the view is attached.
    @Test func aViewThatWasLaidOutSaysItsSize() {
        let view = View(frame: CGRect(x: 0, y: 0, width: 390, height: 600))
        let session = FakeRelaySession()

        view.layoutIfNeeded()

        let size = view.terminalSize

        #expect(size.cols == view.terminalDimensions.cols)
        #expect(size.rows == view.terminalDimensions.rows)
        #expect(size.cols > 1)
        #expect(size.rows > 1)

        session.resize(to: size)
    }
}
