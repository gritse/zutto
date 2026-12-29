//
//  HomeFoldersTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto

/// Which directories are the home folder of the machine they are on.
struct HomeFoldersTests {
    @Test func thisMacsHomeIsTheOneOfTheAccountAndNoOther() {
        #expect(HomeFolders.isHome(RecentDirectory(path: "/Users/me"), thisMacs: "/Users/me"))
        #expect(!HomeFolders.isHome(RecentDirectory(path: "/Users/me/work"), thisMacs: "/Users/me"))
        #expect(!HomeFolders.isHome(RecentDirectory(path: "/Users/other"), thisMacs: "/Users/me"))
        #expect(!HomeFolders.isHome(RecentDirectory(path: "/root"), thisMacs: "/Users/me"))
        #expect(!HomeFolders.isHome(RecentDirectory(path: "/Users/me"), thisMacs: nil))
    }

    @Test(arguments: ["/root", "/var/root", "/private/var/root", "/home/me", "/var/home/me", "/Users/me"])
    func aMachinesHomeIsToldByTheUsualPlaces(path: String) {
        #expect(HomeFolders.isHome(RecentDirectory(machine: "Playground", path: path), thisMacs: "/Users/other"))
    }

    @Test(arguments: ["/", "/home", "/Users", "/home/", "/home/me/work", "/root/work", "/srv/api", "/data/home/me", "/Users/me/work"])
    func otherDirectoriesOfAMachineAreNoHome(path: String) {
        #expect(!HomeFolders.isHome(RecentDirectory(machine: "Playground", path: path), thisMacs: "/srv/api"))
    }
}
