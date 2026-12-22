//
//  SidebarDropRuleTests.swift
//  ZuttoTests
//

import SidebarOutline
import Testing
@testable import Zutto
@testable import ZuttoRelay

/// Where a drag in the sidebar lands: each kind that is dragged, at each kind of place.
///
/// The sidebar:
/// ```
/// This Mac    1  2  a(3 b(4))  c()  d(5), collapsed  6
/// Work        7  e(8)  9
/// Attic       10, collapsed
/// Shed        11, whose agent does not answer
/// ```
struct SidebarDropRuleTests {
    typealias Place = OutlinePlace<SidebarRowID>

    private struct Row: Identifiable {
        let id: SidebarRowID
    }

    private static let work = SidebarRowID.section(.machine("Work"))
    private static let attic = SidebarRowID.section(.machine("Attic"))
    private static let shed = SidebarRowID.section(.machine("Shed"))
    private static let thisMac = SidebarRowID.section(.thisMac)
    private static let rule = SidebarDropRule(openSections: [.thisMac, .machine("Work"), .machine("Attic")])

    private static let thisMacsRows = [
        row(1), row(2), folder("a", [row(3), folder("b", [row(4)])]), folder("c"), folder("d", [row(5)], isExpanded: false), row(6),
    ]

    private static let tree = OutlineTree([
        header(thisMac, thisMacsRows),
        header(work, [row(7), folder("e", [row(8)], on: .machine("Work")), row(9)]),
        header(attic, [row(10)], isExpanded: false),
        header(shed, [row(11)]),
    ])

    private static func row(_ id: Int) -> OutlineNode<Row> {
        OutlineNode(Row(id: .workspace(id)))
    }

    private static func header(_ id: SidebarRowID, _ children: [OutlineNode<Row>], isExpanded: Bool = true) -> OutlineNode<Row> {
        OutlineNode(Row(id: id), kind: .header, isExpandable: true, isExpanded: isExpanded, children: children)
    }

    private static func folder(
        _ id: String,
        _ children: [OutlineNode<Row>] = [],
        isExpanded: Bool = true,
        on machine: CatalogMachine = .thisMac
    ) -> OutlineNode<Row> {
        OutlineNode(Row(id: f(id, on: machine)), isExpandable: true, isExpanded: isExpanded, children: children)
    }

    private static func f(_ id: String, on machine: CatalogMachine = .thisMac) -> SidebarRowID {
        .folder(WorkspaceFolder.ID(machine: machine, folder: id))
    }

    /// The answer in the upper half of the row, and in the lower one, each checked to be
    /// its own answer again, as the outline asks once more at the drop.
    private static func answers(
        _ dragged: [SidebarRowID],
        at proposal: Place,
        over: SidebarRowID? = nil,
        in tree: OutlineTree<SidebarRowID> = tree
    ) -> [Place?] {
        [true, false].map { isInUpperHalf in
            let answer = rule.place(for: OutlineDrop(dragged: dragged, proposal: proposal, over: over, isInUpperHalf: isInUpperHalf), in: tree)

            if let answer {
                for half in [true, false] {
                    #expect(rule.place(for: OutlineDrop(dragged: dragged, proposal: answer, over: over, isInUpperHalf: half), in: tree) == answer)
                }
            }

            return answer
        }
    }

    // MARK: A workspace

    /// On a row, and what the two halves of it answer.
    @Test(arguments: [
        (.workspace(2), .between(parent: thisMac, before: .workspace(2)), .between(parent: thisMac, before: f("a"))),
        (.workspace(6), .between(parent: thisMac, before: .workspace(6)), .between(parent: thisMac, before: nil)),
        (.workspace(3), .between(parent: f("a"), before: .workspace(3)), .between(parent: f("a"), before: f("b"))),
        (.workspace(4), .between(parent: f("b"), before: .workspace(4)), .between(parent: f("b"), before: nil)),
        (f("a"), .on(f("a")), .on(f("a"))),
        (f("b"), .on(f("b")), .on(f("b"))),
        (f("c"), .on(f("c")), .on(f("c"))),
        (f("d"), .on(f("d")), .on(f("d"))),
        (thisMac, .between(parent: thisMac, before: .workspace(2)), .between(parent: thisMac, before: .workspace(2))),
        // Its own row: right where it is.
        (.workspace(1), nil, nil),
    ] as [(SidebarRowID, Place?, Place?)])
    func aWorkspaceOnARow(row: SidebarRowID, upper: Place?, lower: Place?) {
        #expect(Self.answers([.workspace(1)], at: .on(row)) == [upper, lower])
    }

    /// Between rows it lands there, at any level; under a collapsed folder, in the folder;
    /// between two groups, last in the upper one.
    @Test(arguments: [
        (.between(parent: thisMac, before: f("a")), .between(parent: thisMac, before: f("a"))),
        (.between(parent: thisMac, before: f("c")), .between(parent: thisMac, before: f("c"))),
        (.between(parent: thisMac, before: nil), .between(parent: thisMac, before: nil)),
        (.between(parent: thisMac, before: .workspace(1)), .between(parent: thisMac, before: .workspace(2))),
        (.between(parent: f("a"), before: .workspace(3)), .between(parent: f("a"), before: .workspace(3))),
        (.between(parent: f("a"), before: nil), .between(parent: f("a"), before: nil)),
        (.between(parent: f("b"), before: nil), .between(parent: f("b"), before: nil)),
        (.between(parent: f("c"), before: nil), .between(parent: f("c"), before: nil)),
        (.between(parent: f("d"), before: .workspace(5)), .on(f("d"))),
        (.between(parent: nil, before: work), .between(parent: thisMac, before: nil)),
        (.between(parent: nil, before: thisMac), nil),
    ] as [(Place, Place?)])
    func aWorkspaceBetweenRows(proposal: Place, expected: Place?) {
        #expect(Self.answers([.workspace(1)], at: proposal) == [expected, expected])
    }

    @Test func aWorkspaceInAFolderOnItsOwnFolderAndOut() {
        #expect(Self.answers([.workspace(3)], at: .on(Self.f("a"))) == [.on(Self.f("a")), .on(Self.f("a"))])
        #expect(Self.answers([.workspace(3)], at: .on(.workspace(1))) == [
            .between(parent: Self.thisMac, before: .workspace(1)),
            .between(parent: Self.thisMac, before: .workspace(2)),
        ])
    }

    // MARK: A folder

    /// On a row of the top level, by the half; among what is in a folder, after that
    /// folder.
    @Test(arguments: [
        (.workspace(1), .between(parent: thisMac, before: .workspace(1)), .between(parent: thisMac, before: .workspace(2))),
        (f("a"), .between(parent: thisMac, before: f("a")), .between(parent: thisMac, before: f("d"))),
        (f("d"), .between(parent: thisMac, before: f("d")), .between(parent: thisMac, before: .workspace(6))),
        (.workspace(6), .between(parent: thisMac, before: .workspace(6)), .between(parent: thisMac, before: nil)),
        (.workspace(3), .between(parent: thisMac, before: f("d")), .between(parent: thisMac, before: f("d"))),
        (f("b"), .between(parent: thisMac, before: f("d")), .between(parent: thisMac, before: f("d"))),
        (.workspace(4), .between(parent: thisMac, before: f("d")), .between(parent: thisMac, before: f("d"))),
        (thisMac, .between(parent: thisMac, before: .workspace(1)), .between(parent: thisMac, before: .workspace(1))),
        (f("c"), nil, nil),
    ] as [(SidebarRowID, Place?, Place?)])
    func aFolderOnARow(row: SidebarRowID, upper: Place?, lower: Place?) {
        #expect(Self.answers([Self.f("c")], at: .on(row)) == [upper, lower])
    }

    @Test(arguments: [
        (.between(parent: thisMac, before: .workspace(2)), .between(parent: thisMac, before: .workspace(2))),
        (.between(parent: thisMac, before: nil), .between(parent: thisMac, before: nil)),
        (.between(parent: thisMac, before: f("c")), .between(parent: thisMac, before: f("d"))),
        (.between(parent: f("a"), before: .workspace(3)), .between(parent: thisMac, before: f("d"))),
        (.between(parent: f("b"), before: nil), .between(parent: thisMac, before: f("d"))),
        (.between(parent: f("d"), before: .workspace(5)), .between(parent: thisMac, before: .workspace(6))),
        (.between(parent: nil, before: work), .between(parent: thisMac, before: nil)),
        (.between(parent: nil, before: thisMac), nil),
    ] as [(Place, Place?)])
    func aFolderBetweenRows(proposal: Place, expected: Place?) {
        #expect(Self.answers([Self.f("c")], at: proposal) == [expected, expected])
    }

    /// Nothing goes into itself.
    @Test(arguments: [
        .on(f("a")),
        .on(.workspace(3)),
        .on(f("b")),
        .on(.workspace(4)),
        .between(parent: f("a"), before: nil),
        .between(parent: f("b"), before: .workspace(4)),
    ] as [Place])
    func aFolderIntoItself(proposal: Place) {
        #expect(Self.answers([Self.f("a")], at: proposal) == [nil, nil])
    }

    /// One that is in another comes out to the top level, after that one at the nearest.
    @Test func aFolderInAFolderComesOut() {
        let after = Place.between(parent: Self.thisMac, before: Self.f("c"))

        #expect(Self.answers([Self.f("b")], at: .on(.workspace(3))) == [after, after])
        #expect(Self.answers([Self.f("b")], at: .between(parent: Self.f("a"), before: nil)) == [after, after])
        #expect(Self.answers([Self.f("b")], at: .on(Self.f("a"))) == [.between(parent: Self.thisMac, before: Self.f("a")), after])
    }

    // MARK: Several

    /// With a folder among them they go as a folder does, and none is the row to stand
    /// before.
    @Test func severalGoTogether() {
        #expect(Self.answers([.workspace(1), Self.f("c")], at: .on(.workspace(3))) == Array(repeating: .between(parent: Self.thisMac, before: Self.f("d")), count: 2))
        #expect(Self.answers([.workspace(1), .workspace(2)], at: .between(parent: Self.thisMac, before: .workspace(1)))
            == Array(repeating: .between(parent: Self.thisMac, before: Self.f("a")), count: 2))
        #expect(Self.answers([.workspace(1), .workspace(7)], at: .on(Self.f("a"))) == [nil, nil])
    }

    // MARK: Groups

    /// Another machine's group takes nothing, wherever in it, nor does a collapsed header
    /// or a machine that does not answer.
    @Test(arguments: [
        .on(work),
        .on(.workspace(7)),
        .on(f("e", on: .machine("Work"))),
        .between(parent: work, before: .workspace(7)),
        .between(parent: work, before: nil),
        .between(parent: f("e", on: .machine("Work")), before: nil),
        .between(parent: nil, before: attic),
        .between(parent: nil, before: nil),
        .on(attic),
        .on(shed),
    ] as [Place])
    func anotherMachine(proposal: Place) {
        #expect(Self.answers([.workspace(1)], at: proposal) == [nil, nil])
        #expect(Self.answers([Self.f("c")], at: proposal) == [nil, nil])
    }

    /// The place between two groups is the end of the upper one, from that one's last row
    /// alone. From the header below it is nothing, also at its upper edge, and also where
    /// the place is in or under a collapsed folder at the end.
    @Test(arguments: [.workspace(1), f("a")] as [SidebarRowID])
    func theEndOfAGroupIsNotReachedFromTheNextHeader(dragged: SidebarRowID) {
        let end = Place.between(parent: Self.thisMac, before: nil)
        let folderAtTheEnd = OutlineTree([
            Self.header(Self.thisMac, [Self.row(1), Self.folder("a"), Self.folder("d", [Self.row(5)], isExpanded: false)]),
            Self.header(Self.work, [Self.row(7)]),
        ])
        let places: [Place] = [.between(parent: nil, before: Self.work), end]

        for place in places {
            #expect(Self.answers([dragged], at: place, over: .workspace(6)) == [end, end])
            #expect(Self.answers([dragged], at: place, over: Self.work) == [nil, nil])
            #expect(Self.answers([dragged], at: place, over: Self.f("d"), in: folderAtTheEnd) == [end, end])
        }

        #expect(Self.answers([dragged], at: .between(parent: Self.f("d"), before: nil), over: Self.work, in: folderAtTheEnd) == [nil, nil])
    }

    @Test func aMachinesOwnHeaderTakesWhatIsItsOwn() {
        let first = Place.between(parent: Self.work, before: .workspace(7))
        let folder = Self.f("e", on: .machine("Work"))

        // From its upper edge, where AppKit proposes the end of what is above it at one
        // level or another, to its lower one.
        let places: [Place] = [
            .between(parent: nil, before: Self.work),
            .between(parent: Self.thisMac, before: nil),
            .between(parent: Self.f("d"), before: nil),
            .on(Self.work),
            first,
        ]

        for place in places {
            #expect(Self.answers([.workspace(9)], at: place, over: Self.work) == [first, first])
            #expect(Self.answers([folder], at: place, over: Self.work) == [first, first])
        }

        let thisMacsFirst = Place.between(parent: Self.thisMac, before: .workspace(1))

        #expect(Self.answers([.workspace(6)], at: .between(parent: nil, before: Self.thisMac), over: Self.thisMac) == [thisMacsFirst, thisMacsFirst])
        #expect(Self.answers([.workspace(9)], at: .between(parent: nil, before: Self.attic), over: Self.attic) == [nil, nil])
        #expect(Self.answers([.workspace(10)], at: .between(parent: nil, before: Self.attic), over: Self.attic) == [nil, nil])
    }

    @Test func aMachinesOwnGroup() {
        let folder = Self.f("e", on: .machine("Work"))

        #expect(Self.answers([.workspace(7)], at: .on(folder)) == [.on(folder), .on(folder)])
        #expect(Self.answers([folder], at: .on(Self.work)) == Array(repeating: .between(parent: Self.work, before: .workspace(7)), count: 2))
        #expect(Self.answers([.workspace(7)], at: .between(parent: nil, before: Self.attic)) == Array(repeating: .between(parent: Self.work, before: nil), count: 2))
        #expect(Self.answers([.workspace(10)], at: .on(Self.attic)) == [nil, nil])
        #expect(Self.answers([.workspace(10)], at: .between(parent: nil, before: Self.shed)) == [nil, nil])
        #expect(Self.answers([.workspace(11)], at: .on(Self.shed)) == [nil, nil])
    }

    /// Without headers the rows are at the root, which is This Mac's group.
    @Test func withoutGroups() {
        let tree = OutlineTree(Self.thisMacsRows)

        #expect(Self.answers([.workspace(1)], at: .between(parent: nil, before: nil), in: tree) == Array(repeating: .between(parent: nil, before: nil), count: 2))
        #expect(Self.answers([.workspace(4)], at: .on(.workspace(2)), in: tree) == [
            .between(parent: nil, before: .workspace(2)),
            .between(parent: nil, before: Self.f("a")),
        ])
        #expect(Self.answers([Self.f("c")], at: .on(.workspace(4)), in: tree) == Array(repeating: .between(parent: nil, before: Self.f("d")), count: 2))
        #expect(SidebarDropRule(openSections: []).place(for: OutlineDrop(dragged: [.workspace(1)], proposal: .on(Self.f("a")), over: Self.f("a"), isInUpperHalf: true), in: tree) == nil)
    }

    // MARK: What is gone

    /// Another Zutto took a row away while the drag went on.
    @Test func whatIsGone() {
        #expect(Self.answers([.workspace(99)], at: .on(Self.f("a"))) == [nil, nil])
        #expect(Self.answers([], at: .on(Self.f("a"))) == [nil, nil])
        #expect(Self.answers([Self.thisMac], at: .on(Self.f("a"))) == [nil, nil])
        #expect(Self.answers([.workspace(1), .workspace(99)], at: .on(Self.f("a"))) == [.on(Self.f("a")), .on(Self.f("a"))])

        for place in [
            .on(Self.f("gone")),
            .on(.workspace(99)),
            .between(parent: Self.f("gone"), before: nil),
            .between(parent: Self.thisMac, before: .workspace(99)),
            .between(parent: Self.thisMac, before: .workspace(3)),
        ] as [Place] {
            #expect(Self.answers([.workspace(1)], at: place) == [nil, nil])
        }
    }
}
