//
//  AboutLink.swift
//  Zutto
//

import Foundation

/// A page about Zutto on the web.
struct AboutLink: Identifiable {
    let title: LocalizedStringResource

    /// Empty while there is no such page: it is not shown then.
    let address: String

    var id: String {
        title.key
    }

    var url: URL? {
        address.isEmpty ? nil : URL(string: address)
    }
}

extension AboutLink {
    /// The one place that has the addresses. App Store Connect is told the first two as well.
    static let all = [
        AboutLink(title: "Privacy Policy", address: "https://zutto.sh/privacy"),
        AboutLink(title: "Support", address: "https://zutto.sh/support"),
        AboutLink(title: "Source Code", address: source),
    ]

    /// The README's chapter on machines that end what runs there at logout.
    static let keepingTabs = AboutLink(title: "Keep Them Running", address: source + "#keeping-sessions-after-logout-and-starting-at-boot")

    private static let source = "https://github.com/gritse/zutto"
}
