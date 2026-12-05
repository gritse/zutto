//
//  StandardStreamsTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// Taking the protocol off the standard descriptors, with pipes in place of the
/// standard three: the test process keeps its own.
@MainActor
struct StandardStreamsTests {
    /// Three pipes that stand for a process's standard input, output and error, each
    /// with the end the process has and the end whoever started it has.
    private struct Standard {
        let input = DescriptorPipes.pipe()
        let output = DescriptorPipes.pipe()
        let errors = DescriptorPipes.pipe()

        func take() throws -> StandardStreams {
            try StandardStreams.take(input: input.reading, output: output.writing, errors: errors.writing)
        }

        func close(with streams: StandardStreams?) {
            for descriptor in [input.reading, input.writing, output.reading, output.writing, errors.reading, errors.writing] {
                Platform.close(descriptor)
            }

            if let streams {
                Platform.close(streams.input)
                Platform.close(streams.output)
            }
        }
    }

    @Test func protocolGetsDescriptorsOfItsOwnThatNoProgramInherits() throws {
        let standard = Standard()
        let streams = try standard.take()

        defer {
            standard.close(with: streams)
        }

        #expect(streams.input > STDERR_FILENO)
        #expect(streams.output > STDERR_FILENO)
        #expect(streams.input != standard.input.reading)
        #expect(streams.output != standard.output.writing)

        // Without this the shell, and every program in it, would hold the connection.
        #expect(DescriptorPipes.isClosedOnExec(streams.input))
        #expect(DescriptorPipes.isClosedOnExec(streams.output))
    }

    @Test func protocolStillReachesWhoeverStartedTheProcess() async throws {
        let standard = Standard()
        let streams = try standard.take()

        defer {
            standard.close(with: streams)
        }

        DescriptorPipes.write([1, 2, 3], to: standard.input.writing)
        DescriptorPipes.write([4, 5], to: streams.output)

        #expect(await DescriptorPipes.read(3, from: streams.input) == [1, 2, 3])
        #expect(await DescriptorPipes.read(2, from: standard.output.reading) == [4, 5])
    }

    /// SwiftTerm prints to standard output in places. A line of it between two frames
    /// would end the connection, so it goes where errors go.
    @Test func whatIsPrintedToStandardOutputGoesWhereErrorsGo() async throws {
        let standard = Standard()
        let streams = try standard.take()

        defer {
            standard.close(with: streams)
        }

        DescriptorPipes.write(Array("printed".utf8), to: standard.output.writing)

        #expect(await DescriptorPipes.read(7, from: standard.errors.reading) == Array("printed".utf8))

        // Nothing of it is on the way to the window.
        #expect(await DescriptorPipes.read(1, from: standard.output.reading, timeout: .milliseconds(100)).isEmpty)
    }

    /// Nothing reads the window's requests from standard input by mistake: whatever
    /// reads it finds the end at once.
    @Test func standardInputReadsNothing() async throws {
        let standard = Standard()
        let streams = try standard.take()

        defer {
            standard.close(with: streams)
        }

        DescriptorPipes.write([1, 2, 3], to: standard.input.writing)

        let (bytes, ended) = await DescriptorPipes.readToEnd(of: standard.input.reading, timeout: .seconds(2))

        #expect(bytes.isEmpty)
        #expect(ended)
    }

    @Test func descriptorThatIsNotOpenIsAFailure() {
        let errors = DescriptorPipes.pipe()
        let input = DescriptorPipes.pipe()

        defer {
            for descriptor in [errors.reading, errors.writing, input.reading, input.writing] {
                Platform.close(descriptor)
            }
        }

        // No descriptor has this number: a process may not have that many.
        let notOpen = getdtablesize()

        #expect(throws: StandardStreams.Failure.duplicating(EBADF)) {
            try StandardStreams.take(input: input.reading, output: notOpen, errors: errors.writing)
        }

        #expect(throws: StandardStreams.Failure.duplicating(EBADF)) {
            try StandardStreams.take(input: notOpen, output: errors.writing, errors: errors.writing)
        }
    }
}
