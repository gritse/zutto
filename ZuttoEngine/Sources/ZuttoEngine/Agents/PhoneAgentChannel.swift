//
//  PhoneAgentChannel.swift
//  ZuttoEngine
//

internal import ZuttoClient
internal import ZuttoProtocol

/// The connection to one machine's agent: the shared library's channel
/// (`RemoteAgentChannel`), which runs the agent's program on the machine's
/// connection, on a way to the machine of its own (`PhoneAsker`). One is made for
/// each handler of a machine's catalog, and goes with it.
///
/// It adds two things. The shared library has one word for a connection that could not
/// be made, a machine not reached. When the channel was answered so at once for no
/// trouble of the machine's (`StandBy`), it remembers that, and whoever hears the
/// handler say that the machine was not reached asks here first (`takeStandBy`). And it
/// says when the machine was heard last, by anything on its link (`heard`).
final class PhoneAgentChannel: AgentConnecting {
    private let asker: PhoneAsker
    private let channel: RemoteAgentChannel

    /// Why the last try to connect was answered at once with no connection, when it
    /// was for no trouble of the machine's.
    private var stoodBy: StandBy?

    /// - Parameters:
    ///   - machine: The machine, as the log names it: by its id, never its host.
    ///   - system: What the machine is, which chooses the agent's program there.
    ///   - asker: A way to the machine of this channel's own.
    ///   - build: The build kind whose agent is reached.
    ///   - hello: How long the agent has to answer `hello`.
    init(machine: Machine.ID, system: MachineSystem, asker: PhoneAsker, build: SessionBuild, hello: Duration) {
        self.asker = asker

        channel = RemoteAgentChannel(
            name: machine.rawValue,
            kind: RemoteMachineKind(system),
            connection: asker,
            build: build,
            helloLimit: hello
        )
    }

    func connect(onReached: (_ isSameConnection: Bool) -> Void) async throws(CatalogTrouble) -> ConnectedAgent {
        stoodBy = nil

        do throws(CatalogTrouble) {
            return try await channel.connect(onReached: onReached)
        } catch {
            if case .notReached = error {
                stoodBy = asker.stoodBy
            }

            throw error
        }
    }

    func send(_ request: CatalogRequest) {
        channel.send(request)
    }

    func disconnect() {
        channel.disconnect()
    }

    func giveUp() {
        channel.giveUp()
    }

    /// The machine's link carries its open terminal too, whose output the agent's answers
    /// wait behind.
    var heard: ContinuousClock.Instant? {
        asker.heard
    }

    /// Why the last try to connect was told to stand by, once: `nil` when it failed
    /// for a trouble, and when this was asked before.
    func takeStandBy() -> StandBy? {
        defer {
            stoodBy = nil
        }

        return stoodBy
    }
}

nonisolated extension RemoteMachineKind {
    /// What a machine is to the shared library, as the person chose it.
    init(_ system: MachineSystem) {
        switch system {
        case .linux: self = .linux
        case .mac: self = .mac
        }
    }
}
