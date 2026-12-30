//
//  PushEnvironment.swift
//  ZuttoEngine
//

internal import Foundation

/// Which of Apple's two services gave this app its token. A message sent through the other
/// one never arrives.
///
/// iOS has no function that says it, and neither does a Debug build: a Release build that
/// Xcode puts on a phone is signed for development too. So it is read from what the app was
/// signed with.
nonisolated enum PushEnvironment: String, Sendable {
    case production
    case sandbox

    /// - Parameters:
    ///   - profile: The provisioning profile in the app, `embedded.mobileprovision`. An
    ///     app from the App Store has none.
    ///   - isSimulator: The Simulator has no profile, and only the sandbox reaches it.
    ///
    /// A profile that cannot be read counts as none, as Apple says that its form may
    /// change: then it is a developer's own build that gets no messages.
    init(profile: Data?, isSimulator: Bool) {
        self = isSimulator || profile.flatMap(Self.entitled(by:)) == "development" ? .sandbox : .production
    }

    /// What the profile entitles the app to (`aps-environment`). It is a property list
    /// inside a signed message, of which nothing is checked here: nobody but the system
    /// decides what the app may do.
    private static func entitled(by profile: Data) -> String? {
        struct Profile: Decodable {
            struct Entitlements: Decodable {
                let environment: String?

                enum CodingKeys: String, CodingKey {
                    case environment = "aps-environment"
                }
            }

            let entitlements: Entitlements

            enum CodingKeys: String, CodingKey {
                case entitlements = "Entitlements"
            }
        }

        guard let start = profile.range(of: Data("<?xml".utf8)),
              let end = profile.range(of: Data("</plist>".utf8), in: start.upperBound..<profile.endIndex)
        else {
            return nil
        }

        return try? PropertyListDecoder().decode(Profile.self, from: profile[start.lowerBound..<end.upperBound]).entitlements.environment
    }
}
