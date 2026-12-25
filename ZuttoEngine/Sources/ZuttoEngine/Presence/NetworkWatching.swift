//
//  NetworkWatching.swift
//  ZuttoEngine
//

/// Says when the phone's network changed: another one carries its data, or one came
/// or went. The phone's own asks the system (`SystemNetworkWatch`); a test plays one
/// (`FakeNetworkWatch`).
protocol NetworkWatching: AnyObject {
    /// Called on the main actor at each change. The network as it is when the watch
    /// begins is no change.
    var onChange: () -> Void { get set }
}
