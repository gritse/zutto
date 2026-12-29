//
//  MachineConnection.swift
//  Zutto
//

import ZuttoProtocol

/// An app's way to one machine: everything for the machine, its agent's connection and
/// each of its tabs', rides one connection, on which the agent's program is run. On
/// the Mac it is the system's `ssh` over the machine's shared connection
/// (`SSHMachineConnection`); a test plays one, and an app that reaches its machines
/// otherwise, as through an SSH library, hands in its own.
///
/// What uses it, the channel to the machine's agent (`RemoteAgentChannel`) and a tab's
/// client, asks in two steps, so that nothing is run for a tab that closed while the
/// connection was being made. All of it is called on the main actor.
public protocol MachineConnection: AnyObject {
    /// Waits until the connection to the machine is there, making it when it is not.
    /// The machine's agent and every one of its tabs may ask at once: they wait for
    /// one try, and whoever asks while it is under way gets what it comes to. A
    /// connection that was put in doubt is proven by the next try (`doubt`), and one
    /// that is dead is replaced by it (`replace`).
    ///
    /// - Returns: `nil` once it is there, or why it could not be made.
    func whenOpen() async -> SessionLaunchError?

    /// Runs the machine's agent with a command's words on the connection, its
    /// standard input and output as a transport. Asked once `whenOpen` said the
    /// connection is there. Nobody limits how long it takes: it answers within a
    /// limit of its own.
    ///
    /// - Throws: Why no program was run. Whoever asked puts nothing in doubt for it:
    ///   a machine that refuses one more program on a connection that works is
    ///   `sessionsRefused`, and when no program was run because the connection is
    ///   gone, whoever fills this sees to the connection itself.
    func run(_ command: AgentCommand) async throws(SessionLaunchError) -> any MachineProgram

    /// Something that rode the connection got no answer, or what carried it failed:
    /// the connection may be one whose network is gone.
    ///
    /// It ends nothing. The connection may well be good: a session whose process is
    /// stopped says no `hello` in time, and a request can wait behind another that
    /// takes long. So the programs that ride it run on, and the next try that
    /// `whenOpen()` starts, not one under way, proves the connection with something
    /// that goes through it to the machine and back, within a limit the app chooses.
    /// A connection that answers is kept, with every program on it. Only one that
    /// does not answer is ended, and `whenOpen()` then says so or makes another.
    func doubt()

    /// The connection is dead: this device slept, and nothing came over it in the time
    /// an answer has. Proving it would only wait for what does not come, so the next
    /// try that `whenOpen()` starts ends it, with every program on it, and makes
    /// another; a try under way, which may hang on the dead one, is made anew, and
    /// whoever waits for it gets what the new one comes to.
    ///
    /// Only an app that asks for a check after a sleep is told so
    /// (`CatalogHandler.Times.wakeCheck`). One that says nothing else takes it as a
    /// doubt.
    func replace()

    /// Which connection there is, as a number that is another one for each that was
    /// made, or `nil` from a way that does not count them. The same one after
    /// `whenOpen()` as before says that every program that rode it still does.
    var number: Int? { get }
}

extension MachineConnection {
    public func replace() {
        doubt()
    }

    public var number: Int? {
        nil
    }
}
