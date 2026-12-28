//
//  PictureCompression.swift
//  Zutto
//

import ZuttoDeflate

/// Makes the pixels of a picture smaller for the way to a window, as the kitty
/// graphics protocol takes them with `o=z`: a zlib stream. This is the one place that
/// knows what compresses them.
nonisolated enum PictureCompression {
    /// The bytes as a zlib stream, or `nil` when that is not smaller than they are, or
    /// larger than `limit`. zlib stops once it has written that much, so a large picture
    /// there is little room for does not take the time of a whole one.
    static func compressed(_ bytes: [UInt8], within limit: Int = .max) -> [UInt8]? {
        let capacity = min(bytes.count - 1, limit)

        guard capacity > 0 else {
            return nil
        }

        let stream = [UInt8](unsafeUninitializedCapacity: capacity) { output, written in
            written = zutto_deflate(bytes, bytes.count, output.baseAddress, capacity)
        }

        return stream.isEmpty ? nil : stream
    }
}
