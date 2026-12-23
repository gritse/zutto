//
//  ThemeChoice.swift
//  Zutto
//

/// The `theme` setting as the settings window changes it: one theme, or one each for the
/// light and the dark appearance.
nonisolated struct ThemeChoice: Equatable, Sendable {
    /// The theme in each appearance, or `nil` where the setting names none.
    var light: String?
    var dark: String?

    /// Whether the two are chosen apart.
    var followsAppearance: Bool

    /// Reads the setting's value, `nil` for a config without a theme.
    init(_ value: String?) {
        let setting = value.map(ThemeSetting.init)

        light = setting?.nameGiven(isDark: false)
        dark = setting?.nameGiven(isDark: true)
        followsAppearance = light != nil || dark != nil

        if !followsAppearance {
            both = value
        }
    }

    /// The one theme for both appearances. Choosing it gives it to both.
    var both: String? {
        get {
            light ?? dark
        }
        set {
            light = newValue
            dark = newValue
        }
    }

    /// The setting's value that says this, or `nil` for no theme. When the two are not
    /// chosen apart any more, the one in use stays, for both.
    func value(isDark: Bool) -> String? {
        guard followsAppearance else {
            return isDark ? dark ?? light : light ?? dark
        }

        return ThemeSetting.value(light: light, dark: dark)
    }

    /// Whether the two can be chosen apart: from a theme there is, whose name has no comma,
    /// which would end it in the setting.
    var canFollowAppearance: Bool {
        followsAppearance || both.map { !$0.contains(",") } ?? false
    }
}
