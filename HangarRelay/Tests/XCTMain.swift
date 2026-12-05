import Testing

// Where the tests' program starts on Linux, written out. SwiftPM would generate one,
// with a list of XCTest cases beside it that imports XCTest, and the static Linux SDK
// has no XCTest. A file of this name in `Tests/` takes its place, and no list is made.
// Swift Testing finds its tests itself.
await Testing.__swiftPMEntryPoint() as Never
