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
        AboutLink(title: "Privacy Policy", address: ""),
        AboutLink(title: "Support", address: ""),
        AboutLink(title: "Source Code", address: "https://github.com/gritse/zutto"),
    ]
}
