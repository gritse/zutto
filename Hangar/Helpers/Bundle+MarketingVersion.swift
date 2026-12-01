//
//  Bundle+MarketingVersion.swift
//  Hangar
//

import Foundation

extension Bundle {
    /// The version the person sees, such as `0.3`. Empty for a bundle that states none.
    var marketingVersion: String {
        object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }
}
