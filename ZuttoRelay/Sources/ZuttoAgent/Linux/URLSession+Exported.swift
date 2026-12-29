//
//  URLSession+Exported.swift
//  Zutto Agent
//

// URLSession, which is Foundation's own on a Mac and a module beside it on Linux, handed to
// every file of the library, so that what sends a message is one code for both, with no
// `#if`. A build for a Mac leaves this folder out.
@_exported import FoundationNetworking
