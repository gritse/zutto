//
//  SessionPipesTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import HangarKit
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// The pipes between the app and a session process, without a process.
@MainActor
struct SessionPipesTests {
    /// No program the app starts otherwise, such as the shell of a tab whose view
    /// runs it, may get an end of a session's pipes: it would keep the pipe open
    /// after the app is gone.
    @Test func noProgramInheritsAnyOfTheFourEnds() throws {
        let pipes = try SessionPipes()

        defer {
            pipes.closeAll()
        }

        for descriptor in [pipes.childInput, pipes.toChild, pipes.childOutput, pipes.fromChild] {
            #expect(DescriptorPipes.isClosedOnExec(descriptor))
        }
    }

    @Test func whatTheAppWritesIsTheChildsInputAndWhatTheChildWritesReachesTheApp() async throws {
        let pipes = try SessionPipes()

        defer {
            pipes.closeAll()
        }

        DescriptorPipes.write([1, 2, 3], to: pipes.toChild)
        DescriptorPipes.write([4, 5], to: pipes.childOutput)

        #expect(await DescriptorPipes.read(3, from: pipes.childInput) == [1, 2, 3])
        #expect(await DescriptorPipes.read(2, from: pipes.fromChild) == [4, 5])
    }

    /// Once the app has closed the child's ends, nobody holds them: the app reads
    /// the end, as it does when a session process is gone.
    @Test func appReadsTheEndOnceTheChildsEndsAreClosed() async throws {
        let pipes = try SessionPipes()

        pipes.closeChildEnds()

        let (bytes, ended) = await DescriptorPipes.readToEnd(of: pipes.fromChild, timeout: .seconds(2))

        #expect(bytes.isEmpty)
        #expect(ended)

        close(pipes.toChild)
        close(pipes.fromChild)
    }
}
