//
//  Forgiving.swift
//  Zutto
//

/// A value inside a message that costs only itself when it is not what it should be: read as
/// `nil` then, where the message would else not be read at all. For what an app and an agent of
/// different versions say to each other and can do without (`CatalogClient`,
/// `CatalogPushRules`).
nonisolated struct Forgiving<Value: Decodable>: Decodable {
    let value: Value?

    init(from decoder: any Decoder) {
        value = try? Value(from: decoder)
    }
}

nonisolated extension KeyedDecodingContainer {
    /// A field that is `nil` when it is missing or something else than it should be.
    func forgiving<Value: Decodable>(_ type: Value.Type, forKey key: Key) -> Value? {
        (try? decodeIfPresent(Forgiving<Value>.self, forKey: key))?.value
    }

    /// A list without those of its values that are something else, or `nil` when it is no list.
    func forgiving<Value: Decodable>(listOf type: Value.Type, forKey key: Key) -> [Value]? {
        forgiving([Forgiving<Value>].self, forKey: key)?.compactMap(\.value)
    }

    /// Named values without those that are something else, or `nil` when it is no object.
    func forgiving<Value: Decodable>(namesOf type: Value.Type, forKey key: Key) -> [String: Value]? {
        forgiving([String: Forgiving<Value>].self, forKey: key)?.compactMapValues(\.value)
    }
}
