//
//  LookFile.swift
//  ZuttoEngine
//

/// How the terminals look, as `look.json` has it: `{"format":1,"text_size":15}`.
nonisolated struct LookFile: Codable, Equatable, Sendable {
    static let textSizes = 9...24
    static let standardTextSize = 13

    var format = KeptFormat.current
    var textSize: Int

    private enum CodingKeys: String, CodingKey {
        case format
        case textSize = "text_size"
    }
}
