//
//  CatalogArrangingTests.swift
//  ZuttoRelayTests
//

import Foundation
import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// What a catalog's workspaces, folders and order become when they are read, whatever they
/// are: every workspace and every folder is there, found from the top level down.
struct CatalogArrangingTests {
    private typealias T = CatalogBench

    /// A catalog as JSON has it: workspaces and folders by a letter each, with the folder
    /// they are in after a slash, and the order as it is written.
    private static func read(workspaces: String, folders: String, order: String? = nil) throws -> Catalog {
        let workspaces = items(workspaces).map { #"{"id":"\#(id($0.name))","number":1\#($0.parent)}"# }.joined(separator: ",")
        let folders = items(folders).map { #"{"id":"\#(id($0.name))","name":"\#($0.name)"\#($0.parent)}"# }.joined(separator: ",")
        let order = order.map { #","order":"# + $0 } ?? ""
        let json = #"{"id":"X","revision":7,"sessions":[],"splits":[],"workspaces":[\#(workspaces)],"folders":[\#(folders)]\#(order)}"#

        return try JSONDecoder().decode(Catalog.self, from: Data(json.utf8))
    }

    private static func items(_ text: String) -> [(name: Substring, parent: String)] {
        text.split(separator: " ").map { item in
            let parts = item.split(separator: "/")

            return (parts[0], parts.count > 1 ? #","folder":"\#(id(parts[1]))""# : "")
        }
    }

    /// The id of a letter's item, which ends in the letter's own byte.
    private static func id(_ name: some StringProtocol) -> String {
        "00000000-0000-4000-8000-0000000000" + String(name.utf8.first ?? 0, radix: 16).uppercased()
    }

    private static func ids(_ names: String) -> String {
        "[" + names.map { #""\#(id(String($0)))""# }.joined(separator: ",") + "]"
    }

    /// The whole of a catalog in words, each folder with what is in it.
    private static func shape(_ catalog: Catalog, of parent: String? = nil) -> String {
        catalog.siblings(in: parent)
            .map { item in
                let name = item.id.suffix(2)
                let letter = UInt8(name, radix: 16).map { String(UnicodeScalar($0)) } ?? "?"

                return item.folder == nil ? letter : "\(letter)(\(shape(catalog, of: item.id)))"
            }
            .joined(separator: " ")
    }

    @Test func withoutAnOrderTheWorkspacesComeFirst() throws {
        let catalog = try Self.read(workspaces: "b/F a c/F", folders: "G F")

        #expect(Self.shape(catalog) == "a G() F(b c)")
    }

    @Test func withoutFoldersThereIsNoOrder() throws {
        let catalog = try Self.read(workspaces: "b a", folders: "")

        #expect(Self.shape(catalog) == "b a")
        #expect(catalog.order == nil)
    }

    @Test func theOrderMixesBothKindsAtEveryLevel() throws {
        let catalog = try Self.read(workspaces: "a b/F c d/G", folders: "F G/F", order: Self.ids("FcGabd"))

        #expect(Self.shape(catalog) == "F(G(d) b) c a")
    }

    /// What is wrong in a file, and what becomes of it.
    @Test(arguments: [
        // Ids that are missing are last, and those of nothing count for nothing.
        ("a b", "F", #"["\#(id("F"))"]"#, "F() a b"),
        ("a b", "F", ids("zFyb"), "F() b a"),
        // One that is there twice counts the first time.
        ("a b", "F", ids("bFabF"), "b F() a"),
        // An order that is none, or has the wrong things in it.
        ("a b", "F", "[]", "a b F()"),
        ("a b", "F", "null", "a b F()"),
        ("a b", "F", "[1,2]", "a b F()"),
        ("a b", "F", #""F""#, "a b F()"),
        // A folder that is not there.
        ("a/z b", "F/y", ids("Fab"), "F() a b"),
        // A workspace is no folder.
        ("a b/a", "F/b", ids("Fab"), "F() a b"),
        // Folders in themselves, in each other, and one that hangs from those.
        ("a/F", "F/F", ids("Fa"), "F(a)"),
        ("a/F b/G", "F/G G/F", ids("FGab"), "F(G(b) a)"),
        ("a/F b/G", "F/G G/F", ids("GFab"), "G(F(a) b)"),
        ("a/H", "F/G G/H H/F K/G", ids("aGFHK"), "G(F(H(a)) K())"),
    ])
    func whateverAFileHasNothingIsLost(workspaces: String, folders: String, order: String, shape: String) throws {
        let catalog = try Self.read(workspaces: workspaces, folders: folders, order: order)

        #expect(Self.shape(catalog) == shape)

        // It is written whole, and read as the same.
        #expect(try JSONDecoder().decode(Catalog.self, from: JSONEncoder().encode(catalog)) == catalog)
    }

    /// Random files, with parents and orders of anything: each workspace and folder is
    /// found from the top level down, once.
    @Test func everythingIsFoundInAnyFile() throws {
        var random = SystemRandomNumberGenerator()
        let workspaces = "abcdefgh".map(String.init)
        let folders = "FGHKLM".map(String.init)

        for _ in 0..<500 {
            func some(_ names: [String]) -> String {
                names.map { Bool.random(using: &random) ? $0 : $0 + "/" + (folders + ["z"]).randomElement(using: &random)! }
                    .joined(separator: " ")
            }

            let order = (0..<Int.random(in: 0...20, using: &random)).map { _ in (workspaces + folders + ["y"]).randomElement(using: &random)! }
            let (workspacesText, foldersText) = (some(workspaces), some(folders))
            let catalog = try Self.read(workspaces: workspacesText, folders: foldersText, order: Self.ids(order.joined()))
            let input = Comment(rawValue: "workspaces \(workspacesText), folders \(foldersText), order \(order.joined())")

            #expect(Self.shape(catalog).filter(\.isLetter).sorted() == (workspaces + folders).joined().sorted(), input)
            #expect(try JSONDecoder().decode(Catalog.self, from: JSONEncoder().encode(catalog)) == catalog, input)
        }
    }
}
