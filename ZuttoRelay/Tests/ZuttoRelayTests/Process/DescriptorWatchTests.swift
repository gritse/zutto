//
//  DescriptorWatchTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The watch on a descriptor, over the reading end of a real pipe, whose writing
/// end the test keeps: writing there finds nobody to read once the watch closed
/// the reading end.
@MainActor
struct DescriptorWatchTests {
    /// A watch on a pipe's reading end, and the pipe's writing end.
    private struct Watched {
        let watch: DescriptorWatch
        let reading: Int32
        let writing: Int32

        init() {
            let (reading, writing) = DescriptorPipes.pipe()

            DescriptorFlags.setNonBlocking(reading)
            DescriptorFlags.setNonBlocking(writing)

            // Writing to a pipe nobody reads raises SIGPIPE, which would end the tests.
            DescriptorFlags.setNoSigPipe(writing)

            self.reading = reading
            self.writing = writing
            watch = DescriptorWatch(reading)
        }

        /// Whether the watch closed the reading end: writing finds nobody to read.
        /// What is written while it is open waits in the pipe.
        var isClosed: Bool {
            DescriptorPipes.write([0], to: writing) < 0 && errno == EPIPE
        }
    }

    /// A watch that is closed while its handler is under way closes the descriptor
    /// only once that call is over, so that the handler never reads a descriptor
    /// that was closed under it, and is not called again.
    @Test func closeWaitsForTheHandlerThatIsUnderWay() async {
        let pipe = Watched()
        let entered = Flag()
        let release = Flag()
        let calls = Collected<Int>()

        pipe.watch.whenReadable {
            calls.add(1)
            entered.raise()

            while !release.isRaised {
                usleep(1000)
            }
        }

        DescriptorPipes.write([1], to: pipe.writing)

        await waitUntil { entered.isRaised }

        pipe.watch.close()

        // Nothing to wait for: the descriptor must stay open while the handler runs.
        try? await Task.sleep(for: .milliseconds(200))

        #expect(!pipe.isClosed)

        release.raise()

        await waitUntil { pipe.isClosed }

        #expect(pipe.isClosed)
        #expect(calls.all.count == 1)

        close(pipe.writing)
    }

    /// A handler that takes another's place is the only one called from then on,
    /// and the descriptor stays open.
    @Test func handlerThatReplacesAnotherIsTheOnlyOneCalled() async {
        let pipe = Watched()
        let first = Flag()
        let read = Collected<UInt8>()
        let reading = pipe.reading

        pipe.watch.whenReadable {
            first.raise()
        }

        pipe.watch.whenReadable {
            var byte: UInt8 = 0

            if Platform.read(reading, &byte, 1) == 1 {
                read.add(byte)
            }
        }

        DescriptorPipes.write([7], to: pipe.writing)

        await waitUntil { !read.all.isEmpty }

        #expect(read.all == [7])
        #expect(!first.isRaised)
        #expect(!pipe.isClosed)

        pipe.watch.whenReadable(nil)
        pipe.watch.close()

        await waitUntil { pipe.isClosed }

        #expect(pipe.isClosed)

        close(pipe.writing)
    }

    /// A watch closed while the source it replaced is still stopping closes the
    /// descriptor once both have stopped, and once only: a descriptor that takes
    /// its number afterwards stays open. Closing it again does nothing.
    @Test func closeWhileAReplacedSourceStopsClosesOnce() async {
        for _ in 0..<50 {
            let pipe = Watched()

            pipe.watch.whenReadable {}
            pipe.watch.whenReadable {}
            pipe.watch.close()
            pipe.watch.close()

            await waitUntil { pipe.isClosed }

            #expect(pipe.isClosed)

            // Most often the number the pipe's end had.
            let next = open("/dev/null", O_RDONLY | O_CLOEXEC)

            try? await Task.sleep(for: .milliseconds(20))

            #expect(fcntl(next, F_GETFD) >= 0)

            close(next)
            close(pipe.writing)
        }
    }
}
