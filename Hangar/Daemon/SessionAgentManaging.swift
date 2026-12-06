//
//  SessionAgentManaging.swift
//  Hangar
//

/// The launch agent that is Hangar's daemon, as the system has it: whether it is
/// registered, registering it, and starting it again. The live one asks the system's
/// service management (`SystemSessionAgent`). A test hands in a fake, and so does the
/// app that hosts the tests: no test registers, unregisters or starts a real agent.
///
/// Registering is what makes the system start the daemon, now and at every login,
/// and what puts Hangar under Login Items & Extensions, where the person can turn
/// it off. So it is done when a session is first asked for, never at launch.
protocol SessionAgentManaging: AnyObject {
    /// Where the agent stands with the system now.
    var status: SessionAgentStatus { get }

    /// Registers the agent, which starts the daemon.
    func register() throws(SessionAgentError)

    /// Takes the agent away from the system, which ends the daemon. The sessions
    /// it started run on.
    func unregister() async throws(SessionAgentError)

    /// Has the system end the daemon and start it again.
    func kickstart() async throws(SessionAgentError)

    /// Shows the person where they turn Hangar's background activity on and off.
    func openLoginItemsSettings()
}
