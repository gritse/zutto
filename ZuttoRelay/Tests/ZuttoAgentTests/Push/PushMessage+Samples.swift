//
//  PushMessage+Samples.swift
//  ZuttoAgentTests
//

import Foundation
@testable import ZuttoAgent

nonisolated extension PushMessage {
    /// The address of the samples' phone, which nobody may see but the server.
    static let sampleAddress = "AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8"

    /// A message as long as every message is, for this server.
    static func sample(for endpoint: URL = URL(string: "https://push.example/v1/push")!) -> PushMessage {
        PushMessage(endpoint: endpoint, address: sampleAddress, topic: "uphy7SQGErDpW_xJCkoZSLTjCUeTY_Vb", body: Data((0..<2_162).map { UInt8($0 % 251) }))
    }
}
