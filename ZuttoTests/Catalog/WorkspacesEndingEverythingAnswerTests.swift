//
//  WorkspacesEndingEverythingAnswerTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoRelay

/// "End All Sessions and Quit" in the window from the agent's answer on: the agent
/// let go of, what is left ended, and the quit; a refusal or an agent given up ends
/// it; a launch agent still loaded is said and the app stays; a quit asked meanwhile
/// waits, but the Mac's own.
struct WorkspacesEndingEverythingAnswerTests {
    private typealias Samples = EndingEverythingSamples

    /// Once every holder is gone the agent answers: it is let go of first, so that
    /// the window does not start it again, then the rest is ended.
    @Test func theAgentsAnswerLetsGoOfItAndEndsTheRest() {
        var state = Samples.ending()

        let effects = workspacesReduce(state: &state, action: .catalog(.replied(.thisMac, .done(id: 2, revision: 4))))

        #expect(Array(effects.suffix(2)) == [.catalog(.disconnect(.thisMac)), .daemon(.endEverything(leftovers: [Samples.left]))])
        #expect(state.endingEverything == .endingTheRest)
    }

    @Test func aRefusalEndsTheEndingAndQuitsNothing() {
        var state = Samples.ending()

        let effects = workspacesReduce(state: &state, action: .catalog(.replied(.thisMac, .refused(id: 2, "end"))))

        #expect(!effects.contains(.daemon(.endEverything(leftovers: [Samples.left]))))
        #expect(state.endingEverything == nil)
    }

    /// An agent that hands over answers 76, which the handler does not report: the
    /// `end` stays on the list, and is asked again of the next agent with its id.
    @Test func theEndIsAskedAgainOfTheNextAgentAfterAHandOver() {
        var state = Samples.ending()

        let effects = workspacesReduce(state: &state, action: .catalog(.connected(.thisMac, seed: CatalogWindowSamples.seed, build: .tests)))

        #expect(CatalogWindowSamples.sent(effects).contains(.end(id: 2, all: true)))
        #expect(state.endingEverything == .endingSessions(request: 2, leftovers: [Samples.left]))
    }

    /// An agent given up drops what was asked of it: nothing more is ended.
    @Test func anAgentGivenUpEndsTheEnding() {
        var state = Samples.ending()

        workspacesReduce(state: &state, action: .catalog(.unreachable(.thisMac, .agentNotRunning)))

        #expect(state.endingEverything == nil)
    }

    /// A quit asked while the sessions are ended waits; the Mac's own does not, but for the word
    /// to the agents that Zutto goes.
    @Test(arguments: [false, true])
    func aQuitDuringTheEndingWaitsButTheMacsOwn(isSystemShutdown: Bool) {
        for start in [Samples.ending(), Samples.endingTheRest()] {
            var state = start

            let effects = workspacesReduce(state: &state, action: .closing(.quitRequested(isSystemShutdown: isSystemShutdown)))

            #expect(effects == [isSystemShutdown ? .presence(.leave) : .closing(.answerQuit(false))])
            #expect(state.closing.isQuitting == isSystemShutdown)

            if isSystemShutdown {
                #expect(workspacesReduce(state: &state, action: .presence(.goodbyeOver)) == [.closing(.answerQuit(true))])
            }
        }
    }

    /// Once nothing of the agent's runs, the app quits, and the question about
    /// quitting is not asked; quitting lets go of every Mac and their connections.
    @Test func onceEverythingEndedTheAppQuitsWithoutAQuestion() {
        var state = Samples.endingTheRest()

        let effects = workspacesReduce(state: &state, action: .daemon(.everythingEnded(left: [])))

        #expect(effects == [.closing(.quit)])
        #expect(state.closing.isQuitting)
        #expect(state.endingEverything == nil)
        // The machines in the list, whose sessions run on, are told first that Zutto goes.
        #expect(workspacesReduce(state: &state, action: .closing(.quitRequested(isSystemShutdown: false))) == [.presence(.leave)])
        #expect(workspacesReduce(state: &state, action: .presence(.goodbyeOver)) == [.closing(.answerQuit(true))])

        let quitting = workspacesReduce(state: &state, action: .appWillQuit)

        #expect(quitting.contains(.remotes(.disconnectAll)))
        #expect(quitting.contains(.catalog(.disconnect(.machine("Work")))))
    }

    /// A launch agent still loaded, or a system that does not say, is told in the
    /// note, and the app does not quit as if it were done.
    @Test(arguments: [["com.secfolder.Zutto.tests.agent.abc"], nil])
    func whatIsStillLoadedIsSaidAndTheAppStays(left: [String]?) {
        var state = Samples.endingTheRest()

        let effects = workspacesReduce(state: &state, action: .daemon(.everythingEnded(left: left)))

        #expect(effects.isEmpty)
        #expect(!state.closing.isQuitting)
        #expect(state.endingEverything == .failed(left: left))
        #expect(state.catalogNote == .agentNotStopped(left))
        #expect(!state.canEndEverything)
    }
}
