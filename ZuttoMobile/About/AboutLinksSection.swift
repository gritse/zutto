//
//  AboutLinksSection.swift
//  Zutto
//

import SwiftUI

/// The pages outside of the app, and the licenses in it.
struct AboutLinksSection: View {
    let links: [AboutLink]

    var body: some View {
        Section {
            ForEach(links) { link in
                if let url = link.url {
                    Link(destination: url) {
                        Text(link.title)
                    }
                }
            }

            NavigationLink("Licenses") {
                LicensesPage(licenses: License.all)
            }
        }
    }
}

#Preview {
    NavigationStack {
        Form {
            AboutLinksSection(links: [
                AboutLink(title: "Privacy Policy", address: "https://example.com/privacy"),
                AboutLink(title: "Support", address: ""),
            ])
        }
    }
}
