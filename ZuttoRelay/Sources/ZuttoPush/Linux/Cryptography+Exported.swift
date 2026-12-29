//
//  Cryptography+Exported.swift
//  Zutto
//

// swift-crypto, which has CryptoKit's names where there is no CryptoKit, handed to every
// file of the library. Only the Linux build has it, as a package and in this library:
// every other build leaves this folder out (`Apple/Cryptography+Exported.swift`).
@_exported import Crypto
