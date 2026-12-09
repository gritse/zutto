//
//  ImagePasteHandlerTests.swift
//  HangarTests
//

import AppKit
import Testing
@testable import Hangar
@testable import HangarRelayTestSupport

/// The handler of pasted images, with the connections a fake: an upload that is
/// cancelled says nothing, a picture is read from the pasteboard when it is sent, and
/// ⌃V is typed on.
@MainActor
struct ImagePasteHandlerTests {
    private static let machine = RemoteMachine.sample(name: "Playground")
    private static let tab = tabID(2, 1)

    /// Holds an upload until the test lets it go.
    @MainActor
    private final class Hold {
        private var waiting: CheckedContinuation<Void, Never>?
        private(set) var isHolding = false

        func wait() async {
            isHolding = true

            await withCheckedContinuation { waiting = $0 }
        }

        func release() {
            waiting?.resume()
            waiting = nil
        }
    }

    private final class Record {
        var actions: [ImagePasteAction] = []
        var typed: [String] = []
    }

    private func handler(_ connections: FakeRemoteConnections, pasteboard: NSPasteboard = .withUniqueName(), record: Record) -> ImagePasteHandler {
        let handler = ImagePasteHandler(connections: connections, paste: { _, _ in true }, type: { text, _ in record.typed.append(text) }, pasteboard: pasteboard)

        handler.onAction = { record.actions.append($0) }

        return handler
    }

    @Test func anUploadThatIsCancelledSaysNothing() async {
        let connections = FakeRemoteConnections()
        let hold = Hold()
        let record = Record()
        let handler = handler(connections, record: record)

        connections.beforeStaging = { await hold.wait() }
        handler.execute(.stage(Self.tab, .files(["/Users/me/shot.png"]), on: Self.machine))

        await waitUntil(timeout: .seconds(30)) { hold.isHolding }

        handler.cancel(Self.tab)
        hold.release()

        // The upload's task is over once the fake's call is answered; nothing comes of it.
        try? await Task.sleep(for: .milliseconds(200))

        #expect(record.actions.isEmpty)
    }

    @Test func thePictureIsReadFromThePasteboardWhenItIsSent() async throws {
        let connections = FakeRemoteConnections()
        let record = Record()
        let pasteboard = NSPasteboard.withUniqueName()
        let png = try #require(NSBitmapImageRepSample.png)

        defer {
            pasteboard.releaseGlobally()
        }

        pasteboard.clearContents()
        pasteboard.setData(png, forType: .png)

        handler(connections, pasteboard: pasteboard, record: record).execute(.stage(Self.tab, .picture, on: Self.machine))

        await waitUntil(timeout: .seconds(30)) { !record.actions.isEmpty }

        #expect(connections.calls == [.stage([.png(png)], Self.machine)])
        #expect(record.actions == [.staged(Self.tab, paths: ["/tmp/hangar-images-501/Playground-1.png"])])
    }

    @Test func aPictureThatIsGoneIsSaidAtOnce() {
        let record = Record()
        let pasteboard = NSPasteboard.withUniqueName()

        defer {
            pasteboard.releaseGlobally()
        }

        pasteboard.clearContents()
        handler(FakeRemoteConnections(), pasteboard: pasteboard, record: record).execute(.stage(Self.tab, .picture, on: Self.machine))

        #expect(record.actions == [.failed(Self.tab, .unreadable(reason: "the picture is not on the pasteboard any more"))])
    }

    @Test func controlVIsTypedOnAsTheKeyWouldHaveBeen() {
        let record = Record()

        handler(FakeRemoteConnections(), record: record).execute(.passControlV(Self.tab))

        #expect(record.typed == ["\u{16}"])
    }
}

/// Which tabs send images at all: a session the window keeps for a machine, while
/// `remote-image-paste` is on.
@MainActor
struct ImagePasteGateTests {
    @Test func aViewSendsImagesOnlyWhileItsSessionTakesThemAndTheSettingIsOn() throws {
        let session = TerminalSession(tab: tabID(1), config: Config(), session: FakeRelaySession())
        let terminal = try #require(session.terminal)

        #expect(terminal.imagesPasted == nil)

        session.onImagesPasted = { _, _, _ in }

        #expect(terminal.imagesPasted != nil)

        session.apply(Config(values: ["remote-image-paste": ["false"]]))

        #expect(terminal.imagesPasted == nil)

        session.apply(Config())

        #expect(terminal.imagesPasted != nil)
    }

    @Test func theSettingIsOnByDefault() {
        #expect(Config().sendsPastedImages)
        #expect(!Config(values: ["remote-image-paste": ["false"]]).sendsPastedImages)
    }
}
