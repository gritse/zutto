//
//  SidebarOutlineDemoApp.swift
//  SidebarOutlineDemo
//

import SwiftUI

/// Shows Zutto's sidebar without Zutto: today's `List` and the outline on the same
/// content, to compare them and to try drags. It is not shipped, and nothing depends on
/// it. `-content` names what it starts with (`DemoContent`), `-list YES` has it start
/// with today's list, and `-bar YES` puts a bar below the sidebar's rows.
@main
struct SidebarOutlineDemoApp: App {
    @State private var store = DemoStore(
        content: UserDefaults.standard.string(forKey: "content").flatMap(DemoContent.init) ?? .mixed,
        showsOutline: !UserDefaults.standard.bool(forKey: "list"),
        hasBottomBar: UserDefaults.standard.bool(forKey: "bar")
    )

    var body: some Scene {
        Window("Sidebar Outline", id: "demo") {
            DemoView(store: store)
        }
        .defaultSize(width: 800, height: 660)
    }
}
