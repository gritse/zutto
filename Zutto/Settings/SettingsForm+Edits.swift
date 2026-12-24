//
//  SettingsForm+Edits.swift
//  Zutto
//

// What a control's new value changes in the config. The value that is shown changes
// nothing, also one the control would not give itself or that is written in other words,
// as `13` where the file has `13.0`. The one that counts without a line takes the line out
// (`SettingsForm+Changes.swift`).

nonisolated extension SettingsForm {
    /// A box was ticked or cleared.
    func edits(turning key: String, isOn: Bool, on: String, off: String) -> [ConfigEdit] {
        guard isOn != self.isOn(key, off: off) else {
            return []
        }

        return edits(.set(key: key, value: isOn ? on : off), unless: .reset(key: key)) { $0.isOn(key, off: off) }
    }

    /// A word was chosen from a menu.
    func edits(choosing word: String, for key: String) -> [ConfigEdit] {
        word == choice(key) ? [] : edits(.set(key: key, value: word), unless: .reset(key: key)) { $0.choice(key) }
    }

    /// A number was typed or stepped to. It is kept within the range, and whole where the
    /// setting is.
    func edits(entering number: Double, for key: String, in range: ClosedRange<Double>) -> [ConfigEdit] {
        let old = self.number(key)

        guard number != old else {
            return []
        }

        var number = number.clamped(to: range)

        if case .wholeNumber = ConfigSetting.named(key)?.kind {
            number = number.rounded()
        }

        return number == old ? [] : edits(.set(key: key, value: ConfigNumber.text(number)), unless: .reset(key: key)) { $0.number(key) }
    }

    /// A side of the window's size was typed. While the config gives no size, there is none
    /// to change: a side by itself does nothing.
    func edits(entering number: Double, for side: WindowSizeSide) -> [ConfigEdit] {
        givesWindowSize ? edits(entering: number, for: side.key, in: side.range) : []
    }

    /// The person wants the window to open at a size of its own, or no longer does. A side
    /// the config gives already stays as it is.
    func edits(givingWindowSize isGiven: Bool) -> [ConfigEdit] {
        guard isGiven != givesWindowSize else {
            return []
        }

        guard isGiven else {
            return WindowSizeSide.allCases.map { .reset(key: $0.key) }
        }

        return WindowSizeSide.allCases
            .filter { number($0.key) <= 0 }
            .map { .set(key: $0.key, value: ConfigNumber.text($0.usual)) }
    }

    /// The list of the programs that come back was changed: one line with all of them,
    /// or none for an empty list.
    func edits(listing names: [String]) -> [ConfigEdit] {
        let key = "tab-restore-programs"

        guard names != programs else {
            return []
        }

        return [names.isEmpty ? .reset(key: key) : .set(key: key, value: names.joined(separator: ", "))]
    }

    /// A speed was typed.
    func edits(scrollingBy multiplier: ScrollMultiplier) -> [ConfigEdit] {
        let multiplier = ScrollMultiplier(precision: multiplier.precision, discrete: multiplier.discrete)

        guard multiplier != scrollMultiplier else {
            return []
        }

        let key = "mouse-scroll-multiplier"

        return edits(.set(key: key, value: multiplier.configValue), unless: .reset(key: key), shows: \.scrollMultiplier)
    }
}
