//
//  HolderCopyTests.swift
//  HangarTests
//

import Testing
@testable import Hangar

/// Which programs are copies of the agent beside the daemon's own: those of the
/// copies an update left (`<copies>/<build>/Hangar Agent.app/…`), never the agent
/// inside an app, nor another program of the copy.
struct HolderCopyTests {
    private static let own = "/Users/me/Library/Application Support/Hangar/Agents/aaaa/Hangar Agent.app/Contents/MacOS/Hangar Agent"

    @Test(arguments: [
        ("/Users/me/Library/Application Support/Hangar/Agents/aaaa/Hangar Agent.app/Contents/MacOS/Hangar Agent", true),
        ("/Users/me/Library/Application Support/Hangar/Agents/bbbb/Hangar Agent.app/Contents/MacOS/Hangar Agent", true),
        // The agent inside an app, a copy of the other build kind, and anything
        // else are not.
        ("/Applications/Hangar.app/Contents/Helpers/Hangar Agent.app/Contents/MacOS/Hangar Agent", false),
        ("/Users/me/Library/Application Support/Hangar.debug/Agents/bbbb/Hangar Agent.app/Contents/MacOS/Hangar Agent", false),
        ("/Users/me/Library/Application Support/Hangar/Agents/bbbb/Hangar Agent.app/Contents/MacOS/hangar-session", false),
        ("/Users/me/Library/Application Support/Hangar/Agents/x/y/Hangar Agent.app/Contents/MacOS/Hangar Agent", false),
        ("/Users/me/Library/Application Support/Hangar/Agents/../Hangar Agent.app/Contents/MacOS/Hangar Agent", false),
        ("/usr/local/bin/hangar-session", false),
    ])
    func copyIsAnAgentBesideTheOwnCopy(program: String, isCopy: Bool) {
        #expect(Holders.isCopy(program, besideCopyOf: Self.own) == isCopy)
    }
}
