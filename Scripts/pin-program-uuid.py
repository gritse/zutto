#!/usr/bin/env python3
"""Gives Hangar's program the same Mach-O UUID in every build of one bundle identifier.

macOS's Local Network permission (nehelper) recognises an app's processes by the UUID of
the app's main executable, and keeps only the UUID of the executable that is in the app
now. An update brings a new UUID, and programs in sessions whose holder still runs the
older executable are refused ("No route to host") until the session ends. With one
UUID for every build, the older holders stay Hangar to the system.

The program is a stub that holds none of Hangar's code (HangarProgram/main.swift): the
system keeps the formats of log lines, and a debugger finds symbols, by the UUID of the
image they are in, so an image whose UUID stays has to stay the same too. Hangar's code
is in its framework, with a UUID of its own in every build.

    pin-program-uuid.py EXECUTABLE BUNDLE_IDENTIFIER [DSYM_DWARF_FILE]

Rewrites LC_UUID in every slice of EXECUTABLE, and of the dSYM's DWARF file when one is
named, so that the two still match: a dSYM that was named and is not there is an error.
Run after linking and before signing. The linker's signature no longer holds afterwards.
"""
import struct
import sys
import uuid

FAT_MAGIC = 0xCAFEBABE
FAT_MAGIC_64 = 0xCAFEBABF
MH_MAGIC_64 = 0xFEEDFACF
LC_UUID = 0x1B


def pinned_uuid(bundle_identifier, cputype):
    return uuid.uuid5(uuid.NAMESPACE_URL, f'hangar-program:{bundle_identifier}:{cputype}')


def slices(data):
    magic = struct.unpack_from('>I', data, 0)[0]
    if magic in (FAT_MAGIC, FAT_MAGIC_64):
        count = struct.unpack_from('>I', data, 4)[0]
        entry, size = ('>iiIII', 20) if magic == FAT_MAGIC else ('>iiQQII', 32)
        for index in range(count):
            fields = struct.unpack_from(entry, data, 8 + index * size)
            yield fields[2]
    else:
        yield 0


def pin(path, bundle_identifier):
    data = bytearray(open(path, 'rb').read())
    for offset in slices(data):
        magic, cputype, _, _, ncmds = struct.unpack_from('<IiiII', data, offset)
        if magic != MH_MAGIC_64:
            sys.exit(f'{path}: not a 64-bit Mach-O slice at {offset}')
        command = offset + 32
        for _ in range(ncmds):
            cmd, size = struct.unpack_from('<II', data, command)
            if cmd == LC_UUID:
                new = pinned_uuid(bundle_identifier, cputype)
                data[command + 8:command + 24] = new.bytes
                print(f'{path}: UUID of CPU type {cputype} is {new}')
                break
            command += size
        else:
            sys.exit(f'{path}: no LC_UUID in the slice at {offset}')
    open(path, 'wb').write(data)


def main():
    executable, bundle_identifier = sys.argv[1], sys.argv[2]
    pin(executable, bundle_identifier)
    if len(sys.argv) > 3:
        try:
            pin(sys.argv[3], bundle_identifier)
        except FileNotFoundError:
            sys.exit(f'{sys.argv[3]}: no dSYM, which this build makes: its UUID would not be the program\'s')


main()
