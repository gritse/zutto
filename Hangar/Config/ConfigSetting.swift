//
//  ConfigSetting.swift
//  Hangar
//

/// One setting Hangar reads from its config: its key, the values it takes, the value it
/// has when it is not given, and what it means.
///
/// The table of them (`ConfigSetting.all`) is the one place that says which settings
/// there are: `Config` reads values with it, a Ghostty import keeps only what it
/// accepts, and the settings reference at the end of the config is written from it.
nonisolated struct ConfigSetting: Equatable, Sendable {
    let key: String

    let kind: ConfigValueKind

    /// The value it has when it is not given, in the reference's words.
    let defaultValue: String

    /// What it does, in a sentence or two, for the reference.
    let meaning: String

    /// Whether every line that gives it counts, in order, and not only the last one.
    var repeats = false

    /// Whether Hangar can use the value. An empty value puts a setting that is given once
    /// back to its default, as in Ghostty, and is nothing for one that repeats but
    /// `font-family`, whose empty value starts its list anew.
    func accepts(_ value: String) -> Bool {
        guard !value.isEmpty else {
            return !repeats || key == "font-family"
        }

        return kind.accepts(value)
    }
}
