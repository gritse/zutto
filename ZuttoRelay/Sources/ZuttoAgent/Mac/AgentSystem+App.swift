//
//  AgentSystem+App.swift
//  Zutto Agent
//

import Foundation
import ZuttoRelay

// Zutto Agent's program on a Mac: a bundle, inside Zutto or a copy of it the app made,
// whose build is its signature's (`ProgramBuild`), whose number is its bundle's, which
// was installed when its copy's folder was made, and which has a place of its own:
// its build's daemon socket and catalog, the stable link and the login job.

extension AgentSystem {
    /// The agent this program is: its holders are its own copy's and other copies'
    /// beside it (`CopyKinship`).
    static var ofThisApp: AgentSystem {
        AgentSystem(
            reading: .agent,
            program: { Bundle.main.executablePath.map(DaemonProgram.session(executable:)) },
            kinship: { CopyKinship(executable: $0) },
            executable: nil,
            build: { ProgramBuild(bundle: Bundle.main.bundlePath) },
            order: order(saying:log:),
            tools: { StableLink.folder(of: .ofThisApp) },
            ownDaemon: { program, order, _, log in
                await ownDaemon(program: program, order: order, log: log)
            },
            ownConnect: ownConnect,
            sending: { PushSender() }
        )
    }

    /// Where this copy stands against another that keeps the catalog
    /// (`AgentOrder`): its build number, or the one a test has it say, and when its
    /// folder was made. Without a number it cannot be ordered: that is an error, and
    /// it never takes the catalog from another.
    private nonisolated static func order(saying agent: Int?, log: SessionLog) -> AgentOrder? {
        let bundle = Bundle.main.bundlePath
        let installed = AgentOrder.installed((bundle as NSString).deletingLastPathComponent) ?? 0

        guard let number = agent ?? AgentOrder.number(ofBundle: bundle) else {
            log.error("The agent's build number (CFBundleVersion) in \(bundle) cannot be read: it never takes the catalog from another agent")

            return nil
        }

        return AgentOrder(number: number, installed: installed)
    }

    /// The daemon of this copy, on its build's socket, keeping its build's catalog.
    private static func ownDaemon(program: SessionProgram, order: AgentOrder?, log: SessionLog) async -> Int32 {
        // Which build this copy is decides its socket.
        guard let build = ProgramBuild(bundle: Bundle.main.bundlePath) else {
            log.error("The daemon cannot read its own build from \(Bundle.main.bundlePath), and so not its socket")

            return SessionDaemon.Status.noBuild
        }

        let path = DaemonSocket.path(of: .ofThisApp, agent: build)
        let links = CopyLinks(
            link: StableLink.path(of: .ofThisApp),
            loginJob: LoginJob.ofCopy(bundle: Bundle.main.bundlePath, build: build, of: .ofThisApp)
        )

        return await SessionDaemon.run(
            socket: path,
            program: program,
            build: build,
            catalog: CatalogPlace(of: .ofThisApp),
            order: order,
            links: links,
            kinship: ofThisApp.kinship,
            tools: StableLink.folder(of: .ofThisApp),
            sending: ofThisApp.sending(),
            log: log
        )
    }

    /// Passes bytes between the standard input and output and the agent's socket of
    /// the build of the copy this program is, which it finds by its own path, with
    /// the link it may have been started through followed (`Bundle.main` is the
    /// link's folder then).
    private static func ownConnect() async -> Int32 {
        guard let build = StableLink.buildOfThisProgram else {
            SessionProcess.say("\(DaemonProgram.linkName): the program's bundle cannot be read through \(StableLink.thisProgram ?? "its path"), and so not which Zutto's agent to connect to\n")

            return SessionExitStatus.systemFailure
        }

        let path = AgentSocket.path(of: build)

        return await AgentBridge.connect(to: path, lock: CatalogPlace(of: build).lock, name: DaemonProgram.linkName, log: .ofTheSession)
    }
}
