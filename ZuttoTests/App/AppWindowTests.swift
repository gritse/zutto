//
//  AppWindowTests.swift
//  ZuttoTests
//

import AppKit
import Testing
@testable import Zutto

/// Which of the app's windows is Zutto's own, the one a close question is a sheet on,
/// once another window can become main too: Sparkle's update window. The windows here
/// are never put on screen.
@MainActor
struct AppWindowTests {
    private let updateWindow = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: true)
    private let zuttoWindow = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: true)

    /// The window keeps its delegate weakly.
    private let closeGuard = WindowCloseGuard()

    @Test func windowWithTheCloseGuardIsTheAppsWhereverItIsInTheList() {
        closeGuard.install(on: zuttoWindow)

        #expect(AppDelegate.appWindow(among: [updateWindow, zuttoWindow]) === zuttoWindow)
        #expect(AppDelegate.appWindow(among: [zuttoWindow, updateWindow]) === zuttoWindow)
    }

    @Test func withoutTheCloseGuardNoWindowIsTheApps() {
        #expect(AppDelegate.appWindow(among: [updateWindow, zuttoWindow]) == nil)
    }
}
