//
//  LocalizedStringResource+Engine.swift
//  ZuttoEngine
//

internal import Foundation

extension LocalizedStringResource {
    /// A sentence of the engine's own string catalog. Its key is the English sentence,
    /// so that a language without it shows that.
    nonisolated static func engine(_ sentence: String.LocalizationValue) -> LocalizedStringResource {
        LocalizedStringResource(sentence, bundle: #bundle)
    }
}
