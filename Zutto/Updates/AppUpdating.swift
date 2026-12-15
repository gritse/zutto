//
//  AppUpdating.swift
//  Zutto
//

/// What updates the app: it looks for a new version, offers it, and installs it, in
/// windows of its own.
protocol AppUpdating: AnyObject {
    /// Told whether a check can be asked for now, whenever that changes.
    var onCanCheck: (Bool) -> Void { get set }

    /// Goes by these settings from now on. The first call starts the updater, whose
    /// first look may come at once: it is made once the config was read, so that a
    /// config that says `off` is heard before anything is asked.
    func apply(_ settings: UpdateSettings)

    /// Looks for a new version now, for the person, who is shown what is found.
    func checkForUpdates()
}
