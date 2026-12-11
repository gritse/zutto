//
//  InheritedDescriptorsTests.swift
//  ZuttoTests
//

import Darwin
import Testing
@testable import Zutto
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// What the app has open, before its view starts a shell. One test at a time: each
/// marks every descriptor of the process.
@Suite(.serialized)
struct InheritedDescriptorsTests {
    /// A file opened without close-on-exec, as a framework opens one, is listed, and
    /// is closed on exec afterwards.
    @Test func descriptorOpenedWithoutCloseOnExecIsClosedOnExecAfterwards() throws {
        let descriptor = Darwin.open("/dev/null", O_RDONLY)

        try #require(descriptor > STDERR_FILENO)

        defer {
            close(descriptor)
        }

        #expect(!DescriptorPipes.isClosedOnExec(descriptor))
        #expect(InheritedDescriptors.open().contains(descriptor))

        InheritedDescriptors.closeAllOnExec()

        #expect(DescriptorPipes.isClosedOnExec(descriptor))
    }

    /// The standard three are left as they are: a program gets them.
    @Test func standardThreeAreLeftAsTheyAre() {
        let before = (0...STDERR_FILENO).map { fcntl($0, F_GETFD) }

        InheritedDescriptors.closeAllOnExec()

        #expect((0...STDERR_FILENO).map { fcntl($0, F_GETFD) } == before)
    }
}
