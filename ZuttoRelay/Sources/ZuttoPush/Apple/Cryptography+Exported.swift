//
//  Cryptography+Exported.swift
//  Zutto
//

// The cryptography of Apple's systems, handed to every file of the library, which names
// no module for it: the Linux build has swift-crypto in its place, with the same names
// (`Linux/Cryptography+Exported.swift`). So the library has one code for both, with no
// `#if`, and an app for iOS has no cryptography but the system's.
@_exported import CryptoKit
