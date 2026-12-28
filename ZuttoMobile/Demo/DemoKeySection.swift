//
//  DemoKeySection.swift
//  Zutto
//

import SwiftUI

/// In the place of this iPhone's key in the demo. Its key is thrown away with it, so it is not shown: put on
/// a machine, it would let in nobody.
struct DemoKeySection: View {
    var body: some View {
        Section {
            Text("This is the demo: no machine is contacted, whatever you enter, and none needs a key.")
        } header: {
            Text("This iPhone's Key")
        }
    }
}

#Preview {
    Form {
        DemoKeySection()
    }
}
