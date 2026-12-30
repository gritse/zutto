//
//  PreviewDirector.swift
//  ZuttoEngine
//

/// Makes things happen in a made-up store, as another Zutto, a program or the network would: for a preview that
/// shows how a screen takes it, and for a button in the running app while a screen is tried out.
///
/// What it does happens to the played machines, and the store finds out as the real one does of real machines,
/// a few turns of the main actor later. A test, or a preview that wants what came of it, waits with `settle()`.
@MainActor
public final class PreviewDirector {
    #if DEBUG
    let world: PlayedWorld

    init(_ world: PlayedWorld) {
        self.world = world
    }
    #endif

    /// The program in a tab reports another signal, or with `nil` nothing any more: `.needsYou` for a tab that
    /// begins to need the person.
    public func set(_ signal: TabSignal?, of tab: WorkspaceTab.ID) {
        #if DEBUG
        world.report(signal, in: tab)
        #endif
    }

    /// A machine does from now on what brings the store to stand with it so: `.troubled(Trouble(.noAnswer))` for
    /// one that goes, `.connected` for one that comes back. What cannot be reached is as `PreviewMachine` says;
    /// and a host key the phone keeps is not forgotten, so `.hostKeyUnknown` shows as a changed key there.
    public func set(_ standing: Standing, of machine: Machine.ID) {
        #if DEBUG
        world.set(standing, of: machine)
        #endif
    }

    /// The person taps a notification that a tab needs them, once notifications are on; the tab need not be there.
    public func tapNotification(about tab: WorkspaceTab.ID) {
        #if DEBUG
        world.tapNotification(about: tab)
        #endif
    }

    /// Another Zutto closes a tab.
    public func close(_ tab: WorkspaceTab.ID) {
        #if DEBUG
        world.close(tab)
        #endif
    }

    /// Another Zutto opens a tab at the end of a workspace.
    ///
    /// - Returns: The new tab's id; `nil` for a workspace the machine does not have.
    @discardableResult
    public func openTab(in workspace: Workspace.ID, called label: String = "zsh") -> WorkspaceTab.ID? {
        #if DEBUG
        world.openTab(in: workspace, called: label)
        #else
        nil
        #endif
    }

    /// Another Zutto shows a tab from now on: its terminal here is covered with `.shownElsewhere`, until
    /// `showHere()` takes it back.
    public func showElsewhere(_ tab: WorkspaceTab.ID) {
        #if DEBUG
        world.showElsewhere(tab)
        #endif
    }

    /// The shell of a tab ends.
    public func end(_ tab: WorkspaceTab.ID) {
        #if DEBUG
        world.end(tab)
        #endif
    }

    /// The next change that is asked of any machine is refused, with these words as the machine's own.
    public func refuseNextChange(saying words: String) {
        #if DEBUG
        world.refusal = words
        #endif
    }

    /// Lets time pass at once, for what waits for it: a quarter of a minute for a terminal that opens slowly.
    public func pass(_ time: Duration) {
        #if DEBUG
        world.timing.pass(time)
        #endif
    }

    /// Returns once the played machines and the store have nothing more to say to each other for now. What waits
    /// for time to pass still waits.
    public func settle() async {
        #if DEBUG
        await world.settle()
        #endif
    }
}
