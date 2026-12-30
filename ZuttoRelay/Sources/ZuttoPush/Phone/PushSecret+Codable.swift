//
//  PushSecret+Codable.swift
//  Zutto
//

/// Written as its text, for what the phone keeps (`PushShared`).
extension PushSecret: Codable {
    public init(from decoder: any Decoder) throws {
        let value = try decoder.singleValueContainer()

        guard let secret = try PushSecret(text: value.decode(String.self)) else {
            throw DecodingError.dataCorruptedError(in: value, debugDescription: "no secret of \(Self.size) bytes")
        }

        self = secret
    }

    public func encode(to encoder: any Encoder) throws {
        var value = encoder.singleValueContainer()

        try value.encode(text)
    }
}
