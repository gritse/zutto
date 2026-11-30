//
//  NSAppleEventManager+SystemShutdown.swift
//  Hangar
//

import AppKit

extension NSAppleEventManager {
    /// Whether the Apple event being handled is a request to quit because the person is
    /// logging out, restarting or shutting down the Mac. `false` for a plain quit, and
    /// while no event is being handled.
    var isHandlingSystemShutdown: Bool {
        guard let reason = currentAppleEvent?.attributeDescriptor(forKeyword: AEKeyword(kAEQuitReason)) else {
            return false
        }

        switch reason.typeCodeValue {
        case OSType(kAEShutDown), OSType(kAERestart), OSType(kAEReallyLogOut), OSType(kAELogOut): return true
        default: return false
        }
    }
}
