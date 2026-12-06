//
//  ProgramUUIDTests.swift
//  HangarTests
//

import CryptoKit
import Foundation
import MachO
import Testing
@testable import HangarKit

/// The app's program has the same Mach-O UUID in every build of one bundle identifier,
/// which a build phase sets (`Scripts/pin-program-uuid.py`).
///
/// macOS grants the local network by that UUID, and keeps only the one of the program
/// that is in the app now. A session that was started before an update of the app runs
/// the older program: with a UUID that changes from build to build, every program in it
/// is refused from the update on (`docs/server-research.md`, section 12.10). The app
/// that hosts the tests is the built program, the stub that loads Hangar's code from
/// its framework, which has a UUID of its own in every build.
struct ProgramUUIDTests {
    /// The UUID the build phase gives a program: a name-based one (version 5), in
    /// the URL namespace, of the bundle identifier and the kind of processor.
    private func pinnedUUID(bundleIdentifier: String, cpuType: cpu_type_t) -> UUID {
        let namespace = UUID(uuidString: "6BA7B811-9DAD-11D1-80B4-00C04FD430C8")!
        var named = withUnsafeBytes(of: namespace.uuid) { Array($0) }

        named += Array("hangar-program:\(bundleIdentifier):\(cpuType)".utf8)

        var bytes = Array(Insecure.SHA1.hash(data: named).prefix(16))

        bytes[6] = (bytes[6] & 0x0F) | 0x50
        bytes[8] = (bytes[8] & 0x3F) | 0x80

        return NSUUID(uuidBytes: bytes) as UUID
    }

    /// An image this process loaded, as the system loaded it, found by its path:
    /// libraries that are injected come before the program.
    private func image(where isIt: (String) -> Bool) -> UnsafePointer<mach_header_64>? {
        let images = 0..<_dyld_image_count()

        let found = images.first { index in
            _dyld_get_image_name(index).map { isIt(String(cString: $0)) } ?? false
        }

        guard let found, let header = _dyld_get_image_header(found) else {
            return nil
        }

        return UnsafeRawPointer(header).assumingMemoryBound(to: mach_header_64.self)
    }

    private var program: UnsafePointer<mach_header_64>? {
        image { $0 == Bundle.main.executablePath }
    }

    /// The framework with Hangar's code, by the name the program finds it under. A
    /// test run has it loaded from the build's folder, not from the app's.
    private var framework: UnsafePointer<mach_header_64>? {
        let code = URL(filePath: ProgramBuild.codeFromProgramFolder)
        let bundle = "/" + code.deletingLastPathComponent().lastPathComponent + "/"

        return image { $0.contains(bundle) && $0.hasSuffix("/" + code.lastPathComponent) }
    }

    /// How many bytes a section of an image's `__TEXT` holds.
    private func size(of section: String, in header: UnsafePointer<mach_header_64>) -> UInt {
        var size: UInt = 0

        return getsectiondata(header, "__TEXT", section, &size) == nil ? 0 : size
    }

    /// The UUID in the program this process runs, and the kind of processor it is
    /// built for.
    private func programUUID() -> (uuid: UUID, cpuType: cpu_type_t)? {
        guard let header = program else {
            return nil
        }

        var command = UnsafeRawPointer(header).advanced(by: MemoryLayout<mach_header_64>.size)

        for _ in 0..<header.pointee.ncmds {
            let load = command.assumingMemoryBound(to: load_command.self).pointee

            if load.cmd == UInt32(LC_UUID) {
                let uuid = command.assumingMemoryBound(to: uuid_command.self).pointee.uuid

                return (UUID(uuid: uuid), header.pointee.cputype)
            }

            command = command.advanced(by: Int(load.cmdsize))
        }

        return nil
    }

    @Test func builtProgramHasTheUUIDOfItsBundleIdentifierAndNotOneOfItsBuild() throws {
        let identifier = try #require(Bundle.main.bundleIdentifier)
        let program = try #require(programUUID())

        #expect(program.uuid == pinnedUUID(bundleIdentifier: identifier, cpuType: program.cpuType))
    }

    /// The system keeps the formats of a log line by the UUID of the image they are
    /// in, once: in a program whose UUID stays, a later build's lines would be read
    /// with an earlier build's formats. So the program logs nothing, and the code,
    /// which does, is in the framework.
    @Test func builtProgramHoldsNoFormatOfALogLineAndTheFrameworkDoes() throws {
        let program = try #require(program)
        let framework = try #require(framework)

        #expect(size(of: "__oslogstring", in: program) == 0)
        #expect(size(of: "__oslogstring", in: framework) > 0)
    }

    /// Nor does the program hold a Swift type or protocol, which would be code
    /// under the UUID that stays: a type added to `HangarProgram/` fails here.
    @Test func builtProgramHoldsNoSwiftTypeAndTheFrameworkDoes() throws {
        let program = try #require(program)
        let framework = try #require(framework)

        #expect(size(of: "__swift5_types", in: program) == 0)
        #expect(size(of: "__swift5_protos", in: program) == 0)
        #expect(size(of: "__swift5_types", in: framework) > 0)
    }

    /// A debug and a release build are apart to the system, as their daemons, their
    /// sessions and their permissions are.
    @Test func debugAndReleaseBuildsHaveUUIDsOfTheirOwn() {
        let debug = pinnedUUID(bundleIdentifier: "com.secfolder.Hangar.debug", cpuType: CPU_TYPE_ARM64)
        let release = pinnedUUID(bundleIdentifier: "com.secfolder.Hangar", cpuType: CPU_TYPE_ARM64)
        let intel = pinnedUUID(bundleIdentifier: "com.secfolder.Hangar", cpuType: CPU_TYPE_X86_64)

        #expect(Set([debug, release, intel]).count == 3)
    }
}
