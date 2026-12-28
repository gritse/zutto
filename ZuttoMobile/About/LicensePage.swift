//
//  LicensePage.swift
//  Zutto
//

import SwiftUI

/// One license, whole.
struct LicensePage: View {
    let license: License

    @State private var text = ""

    var body: some View {
        ScrollView {
            Text(verbatim: text)
                .font(.footnote)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
        }
        .navigationTitle(Text(verbatim: license.name))
        .navigationBarTitleDisplayMode(.inline)
        .task(id: license) {
            text = license.text ?? ""
        }
    }
}

#Preview {
    NavigationStack {
        LicensePage(license: License.all[0])
    }
}
