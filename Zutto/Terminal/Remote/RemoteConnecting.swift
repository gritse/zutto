//
//  RemoteConnecting.swift
//  Zutto
//

/// Keeps the one connection to each machine that everything for its tabs rides. The
/// live one has the system's `ssh` make and end it (`SSHConnections`). A test, a
/// preview and the app while it hosts the unit tests hand in one that connects to
/// nothing.
///
/// A service of its own, beside what starts sessions: a connection is a machine's and
/// not a tab's. It is made for the first tab, shared by the others, ended when the
/// machine is switched off or reached elsewhere, and it is what the person logs in to.
protocol RemoteConnecting: AnyObject {
    /// Waits until the shared connection to the machine is there, making it when it
    /// is not. Whoever asks while it is being made waits for that one try.
    ///
    /// - Returns: `nil` once it is there, or why it could not be made.
    func whenOpen(to machine: RemoteMachine) async -> SessionLaunchError?

    /// Something that rode the connection to the machine got no answer: a command
    /// had to be cut short, or a session said no `hello` in time. The connection may
    /// be one whose network is gone, which `ssh` still keeps. Whoever asks next has
    /// it proven and not merely looked at, and a connection that then does not answer
    /// either is ended, and another made in its place.
    func doubt(_ machine: RemoteMachine)

    /// The connection to the machine is dead, as after this Mac slept and nothing came
    /// over it any more: whoever asks next has it ended and another made, with nothing
    /// proven first. One being made is given up and made anew, and whoever waits for
    /// it gets the new one.
    func replace(_ machine: RemoteMachine)

    /// Which connection to the machine there is, as a number that is another one for
    /// each that was made, or `nil` before the first. After `whenOpen`, the same number
    /// as before says that everything that rode the connection still does.
    func number(of machine: RemoteMachine) -> Int?

    /// Ends the shared connection to the machine, at once, also when it is still
    /// being made: it is ended the moment it is there. The sessions on the machine
    /// run on.
    func disconnect(from machine: RemoteMachine)

    /// Ends every shared connection this launch knows, when the app quits, whatever
    /// it is doing: one still being made is cut short, and `ssh` is told to end what
    /// listens on its socket all the same. A connection left running is the app's own
    /// process, and keeps the app in the Dock as one that still runs. The sessions on
    /// the machines run on, and the next launch connects again.
    func disconnectAll()

    /// The line a person enters in a terminal to log in to the machine, after which
    /// its tabs connect without being asked anything.
    func loginCommand(for machine: RemoteMachine) -> String

    /// Keeps the images of a paste into a tab on the machine there, one after the
    /// other, over its shared connection, in a folder only the account can read, for
    /// a day (`SSHCommandLine.stageImage`). Nothing is sent of a paste with an image
    /// over `PastedImage.byteLimit`, more than `PastedImage.countLimit` images, or more
    /// than `PastedImage.totalByteLimit` together; when one is not kept, those kept
    /// before it are removed: nothing of a paste that failed stays there.
    ///
    /// - Returns: The path of each image on the machine.
    func stage(_ images: [PastedImage], on machine: RemoteMachine) async throws(ImageStagingError) -> [String]
}
