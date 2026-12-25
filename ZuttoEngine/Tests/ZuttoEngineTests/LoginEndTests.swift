//
//  LoginEndTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoEngine
import ZuttoSSH

/// What a screen is told of each way a login can fail, as a table with a row for
/// everything `ZuttoSSH` can say.
nonisolated struct LoginEndTests {
    private static let shown = SSHHostKey.fresh()
    private static let kept = SSHHostKey.golden

    /// What a screen is told: the kind, the stage, the remedy and the sentence.
    struct Row: Sendable, CustomTestStringConvertible {
        let trouble: SSHTrouble
        let kind: Trouble.Kind
        let stage: ConnectionStage
        let remedy: Remedy
        let sentence: String

        var testDescription: String {
            "\(kind) at \(stage)"
        }
    }

    static let rows = [
        Row(trouble: .offline, kind: .offline, stage: .reaching, remedy: .tryAgain,
            sentence: "This iPhone is offline."),
        Row(trouble: .localNetworkDenied, kind: .localNetworkDenied, stage: .reaching, remedy: .openSettings,
            sentence: "This app may not reach the local network. Allow it in Settings, under Privacy & Security, Local Network."),
        Row(trouble: .unknownName, kind: .unknownName, stage: .reaching, remedy: .tryAgain,
            sentence: "No machine is known by this name."),
        Row(trouble: .noAnswer, kind: .noAnswer, stage: .reaching, remedy: .tryAgain,
            sentence: "The machine does not answer."),
        Row(trouble: .refused, kind: .nothingListens, stage: .reaching, remedy: .tryAgain,
            sentence: "The machine answers, and nothing listens on this port."),
        Row(trouble: .notSSH, kind: .noSSHInCommon, stage: .reaching, remedy: .editMachine,
            sentence: "What answers on this port is no SSH server this app can speak with."),
        Row(trouble: .nothingInCommon, kind: .noSSHInCommon, stage: .reaching, remedy: .editMachine,
            sentence: "What answers on this port is no SSH server this app can speak with."),
        Row(trouble: .unknownHostKey(shown), kind: .hostKeyUnknown, stage: .hostKey, remedy: .compareHostKey,
            sentence: "The machine shows a host key that nobody trusted yet. Compare it with the machine's own before you trust it."),
        Row(trouble: .otherHostKey(shown: shown, kept: .fresh()), kind: .hostKeyChanged, stage: .hostKey, remedy: .compareHostKey,
            sentence: "The machine shows another host key than the trusted one. If it was set up anew, remove it here and add it again."),
        // An ECDSA key where an Ed25519 key is trusted is no update: the library would have been shown the Ed25519 key.
        Row(trouble: .otherHostKey(shown: shown, kept: kept), kind: .hostKeyChanged, stage: .hostKey, remedy: .compareHostKey,
            sentence: "The machine shows another host key than the trusted one. If it was set up anew, remove it here and add it again."),
        Row(trouble: .otherHostKey(shown: kept, kept: shown), kind: .hostKeyChanged, stage: .hostKey, remedy: .compareHostKey,
            sentence: "The machine shows an Ed25519 host key where a key of another kind is trusted, as after an update of its SSH server. If that is what happened, remove the machine here and add it again."),
        Row(trouble: .loginRefused, kind: .loginRefused, stage: .login, remedy: .showPhoneKey,
            sentence: "The machine does not take this iPhone's key for this user. Add the key's line to authorized_keys there."),
        Row(trouble: .keyCannotSign, kind: .phoneKeyUnusable, stage: .login, remedy: .showPhoneKey,
            sentence: "This iPhone's key cannot be used."),
        Row(trouble: .tooSlow, kind: .noAnswer, stage: .login, remedy: .tryAgain,
            sentence: "The machine answered and did not finish the login in time."),
        Row(trouble: .ended(.machineClosed), kind: .connectionLost, stage: .reaching, remedy: .tryAgain,
            sentence: "The connection to the machine was lost."),
        Row(trouble: .ended(.closedHere), kind: .connectionLost, stage: .reaching, remedy: .tryAgain,
            sentence: "The connection to the machine was lost."),
        Row(trouble: .ended(.broke("NIOSSHError")), kind: .connectionLost, stage: .reaching, remedy: .tryAgain,
            sentence: "The connection to the machine was lost."),
        Row(trouble: .channelRefused, kind: .connectionLost, stage: .login, remedy: .tryAgain,
            sentence: "The connection to the machine was lost."),
        Row(trouble: .commandRefused, kind: .connectionLost, stage: .login, remedy: .tryAgain,
            sentence: "The connection to the machine was lost."),
        Row(trouble: .programNotStarted, kind: .connectionLost, stage: .login, remedy: .tryAgain,
            sentence: "The connection to the machine was lost."),
    ]

    @Test(arguments: rows)
    func aFailedLoginIsATroubleWithItsStageRemedyAndSentence(row: Row) throws {
        let trouble = try #require(Trouble(of: row.trouble))

        #expect(trouble.kind == row.kind)
        #expect(trouble.stage == row.stage)
        #expect(trouble.remedy == row.remedy)
        #expect(String(localized: trouble.explanation) == row.sentence)
        #expect(Standing(.failed(row.trouble)) == .troubled(trouble))
    }

    @Test func everyKindOfTroubleThereIsHasARow() {
        #expect(Set(Self.rows.map(\.kind)) == Set(Trouble.Kind.allCases))
    }

    @Test func aLoginThatWasCancelledIsNoTrouble() {
        #expect(Trouble(of: .cancelled) == nil)
    }

    @Test func whereTheEngineIsWithAConnectionIsWhereTheAppStandsWithTheMachine() {
        #expect(Standing(nil) == .connecting(.reaching))
        #expect(Standing(.idle) == .connecting(.reaching))
        #expect(Standing(.trying) == .connecting(.reaching))
        #expect(Standing(.open) == .connected)

        // A doubt ends nothing, and neither does a link the engine let go as nothing rode it.
        #expect(Standing(.doubted) == .connected)
        #expect(Standing(.resting) == .connected)

        // A link that did not prove itself is a machine that does not answer.
        #expect(Standing(.unproven) == .troubled(Trouble(.noAnswer)))

        // Without a key nothing was asked of the machine, so it failed before the machine was reached.
        #expect(Standing(.withoutKey) == .troubled(Trouble(.phoneKeyUnusable, at: .reaching)))
        #expect(Standing(.withoutKey) != .troubled(Trouble(.phoneKeyUnusable)))
    }

    @Test func aTroubleMadeByAScreenHasItsKindsUsualStageAndRemedy() {
        for kind in Trouble.Kind.allCases {
            let row = Self.rows.first { $0.kind == kind && $0.stage == Trouble(kind).stage }

            #expect(row?.remedy == Trouble(kind).remedy, "\(kind)")
        }

        #expect(Trouble(.noAnswer, at: .login).stage == .login)
        #expect(Trouble(.noAnswer, at: .login) != Trouble(.noAnswer))
    }

    @Test func aHostKeyIsShownAsAPersonComparesIt() {
        let ed25519 = HostKey(line: Self.kept.line)
        let ecdsa = HostKey(line: Self.shown.line)

        #expect(ed25519 == HostKey(kind: "ED25519", fingerprint: Self.kept.fingerprint))
        #expect(ed25519.fingerprint.hasPrefix("SHA256:"))
        #expect(ecdsa.kind == "ECDSA")

        let question = HostKeyQuestion(machine: Bench.machineID(1), showing: Self.kept.line)

        #expect(question.shown == ed25519)
        #expect(question.command == "ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub")
        #expect(question.id == question)
    }

    @Test func theHostKeyAMachineShowedIsInTheStateWhole() {
        #expect(ConnectionPhase.failed(.unknownHostKey(Self.shown)).unknownHostKey == Self.shown.line)
        #expect(ConnectionPhase.failed(.otherHostKey(shown: Self.shown, kept: Self.kept)).unknownHostKey == nil)
        #expect(ConnectionPhase.failed(.unknownHostKey(Self.shown)).isAboutAHostKey)
        #expect(ConnectionPhase.failed(.otherHostKey(shown: Self.shown, kept: Self.kept)).isAboutAHostKey)
        #expect(!ConnectionPhase.failed(.loginRefused).isAboutAHostKey)
        #expect(ConnectionPhase.idle.waitsForThePhoneKey && ConnectionPhase.withoutKey.waitsForThePhoneKey)
        #expect(!ConnectionPhase.failed(.keyCannotSign).waitsForThePhoneKey)
    }
}
