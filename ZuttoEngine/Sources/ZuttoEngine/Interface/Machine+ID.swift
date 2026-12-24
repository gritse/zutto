//
//  Machine+ID.swift
//  ZuttoEngine
//

extension Machine {
    /// Made on this phone, once; it stays through every edit. It is a text, so that it
    /// fits a navigation path and `@SceneStorage`.
    public nonisolated struct ID: RawRepresentable, Hashable, Codable, Sendable {
        public let rawValue: String

        public init(rawValue: String) {
            self.rawValue = rawValue
        }
    }
}
