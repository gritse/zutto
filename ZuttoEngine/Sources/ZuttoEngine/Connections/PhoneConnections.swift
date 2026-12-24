//
//  PhoneConnections.swift
//  ZuttoEngine
//

internal import os
internal import ZuttoSSH

/// Carries out the logins, and reports how each ended as an action.
///
/// So far a login is all there is: the machine is reached, shows its host key and
/// takes this phone's key, and the connection is ended again at once. Nothing is run
/// on it and nothing keeps it.
final class PhoneConnections {
    /// Receives an answer, as the action that tells the store.
    var onAction: (ConnectionsAction) -> Void = { _ in }

    private let ssh: any SSHConnecting
    private let limits: SSHLimits
    private let signer: () -> SSHSigner?
    private let hostKey: (HostPlace) -> String?

    /// The logins under way, by their number.
    private var logins: [Int: Task<Void, Never>] = [:]

    /// - Parameters:
    ///   - ssh: What makes a connection to a machine.
    ///   - limits: How long each step of a login may take.
    ///   - signer: What logs in with this phone's key now, or `nil` while there is none.
    ///   - hostKey: The host key that is kept for a place now, as its line. It is asked
    ///     when a login is made, so that a key trusted a moment ago counts.
    init(
        ssh: any SSHConnecting,
        limits: SSHLimits,
        signer: @escaping () -> SSHSigner?,
        hostKey: @escaping (HostPlace) -> String?
    ) {
        self.ssh = ssh
        self.limits = limits
        self.signer = signer
        self.hostKey = hostKey
    }

    func execute(_ effect: ConnectionsEffect) {
        switch effect {
        case .logIn(let request):
            logIn(request)

        case .giveUp(let attempt):
            logins.removeValue(forKey: attempt)?.cancel()
        }
    }

    /// Gives up every login, as the store goes. What they still answer reaches nobody.
    func stop() {
        for login in logins.values {
            login.cancel()
        }

        logins = [:]
    }

    private func logIn(_ request: LoginRequest) {
        guard let signer = signer() else {
            onAction(.loginEnded(request.machine, attempt: request.attempt, .noKey))

            return
        }

        let server = SSHServer(
            host: request.host,
            port: request.port,
            user: request.user,
            hostKey: hostKey(request.place).flatMap(SSHHostKey.init(line:))
        )

        EngineLog.machines.notice("Login \(request.attempt, privacy: .public) to \(request.machine.rawValue, privacy: .public) begins")

        logins[request.attempt] = Task { [ssh, limits] in
            let end: LoginEnd

            do throws(SSHTrouble) {
                let link = try await ssh.link(to: server, as: signer, limits: limits)

                link.close()
                end = .loggedIn
            } catch {
                end = .failed(error)
            }

            EngineLog.machines.notice("Login \(request.attempt, privacy: .public) to \(request.machine.rawValue, privacy: .public) ended: \(end.word, privacy: .public)")

            self.logins[request.attempt] = nil
            self.onAction(.loginEnded(request.machine, attempt: request.attempt, end))
        }
    }
}

nonisolated extension LoginEnd {
    /// How it ended as one word for the log, without what a trouble carries.
    fileprivate var word: String {
        switch self {
        case .loggedIn: "logged in"
        case .noKey: "no key"
        case .failed(let trouble): Trouble(of: trouble)?.kind.rawValue ?? "given up"
        }
    }
}
