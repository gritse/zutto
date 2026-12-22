//
//  ScrollMultiplier+Writing.swift
//  Zutto
//

nonisolated extension ScrollMultiplier {
    /// The setting's value that reads as this.
    var configValue: String {
        "precision:\(ConfigNumber.text(precision)),discrete:\(ConfigNumber.text(discrete))"
    }
}
