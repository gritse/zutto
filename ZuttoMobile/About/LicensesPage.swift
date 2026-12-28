//
//  LicensesPage.swift
//  Zutto
//

import SwiftUI

/// What others made that is in this app, by name.
struct LicensesPage: View {
    let licenses: [License]

    var body: some View {
        List(licenses) { license in
            NavigationLink {
                LicensePage(license: license)
            } label: {
                Text(verbatim: license.name)
            }
        }
        .navigationTitle("Licenses")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    NavigationStack {
        LicensesPage(licenses: License.all)
    }
}
