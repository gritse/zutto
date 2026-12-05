#!/bin/bash
#
# Builds hangar-session for Linux, on a Mac: one static program for each CPU.
#
#   HangarSessionPackage/build.sh [x86_64|aarch64|all] [--tests]
#
# What comes out is in HangarSessionPackage/.build/linux/<cpu>/:
#
#   hangar-session          the program, without its debug information
#   hangar-session.gz       the same, compressed
#   hangar-session.debug    the program as it was linked
#   hangar-session-tests    with --tests: the session side's tests, to run on Linux
#
# It needs the swift.org toolchain of Xcode's Swift version under
# ~/Library/Developer/Toolchains, because Xcode's own cannot use the static Linux SDK,
# and that SDK (swift sdk install). docs/server-research.md, section 12.8, says why
# each flag below is there.

set -euo pipefail

SWIFT_VERSION=6.4.2
TOOLCHAIN="$HOME/Library/Developer/Toolchains/swift-$SWIFT_VERSION-RELEASE.xctoolchain"

package=$(cd "$(dirname "$0")" && pwd)
repository=$(dirname "$package")

fail() {
    echo "build.sh: $1" >&2
    exit 1
}

# What was asked for.

cpus=()
tests=no

for word in "$@"; do
    case $word in
    x86_64 | aarch64) cpus+=("$word") ;;
    all) cpus=(x86_64 aarch64) ;;
    --tests) tests=yes ;;
    *) fail "usage: build.sh [x86_64|aarch64|all] [--tests]" ;;
    esac
done

if [ ${#cpus[@]} -eq 0 ]; then
    cpus=(x86_64)
fi

# What it needs.

[ -x "$TOOLCHAIN/usr/bin/swift" ] ||
    fail "the swift.org toolchain $SWIFT_VERSION is not at $TOOLCHAIN"

swift() {
    "$TOOLCHAIN/usr/bin/swift" "$@"
}

swift sdk list | grep -q static-linux ||
    fail "the static Linux SDK is not installed (swift sdk install)"

# One SwiftTerm for the app and for this program: the manifest's revision has to be
# the one Xcode resolved.

resolved="$repository/Hangar.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
ours=$(sed -n 's/^let swiftTermRevision = "\(.*\)"$/\1/p' "$package/Package.swift")
xcodes=$(grep -A 6 '"identity" : "swiftterm"' "$resolved" | sed -n 's/.*"revision" : "\(.*\)".*/\1/p')

[ -n "$ours" ] && [ "$ours" = "$xcodes" ] ||
    fail "SwiftTerm is at '$ours' in Package.swift and at '$xcodes' in Xcode's Package.resolved"

# SwiftTerm's manifest runs on the Mac, where it would add its views for Apple's
# systems.
export SWIFTTERM_EXCLUDE_APPLE=1

cd "$package"

# What Swift Testing needs to build against musl, as a package: two headers the SDK
# does not have, three of its own parts left out that do not build there or need a
# library only a toolchain has, and that library's name on the linker's path. SwiftPM's
# own build system, because the newer one links tests as a library to load, which a
# static program cannot. No XCTest: the SDK has none (Tests/XCTMain.swift).
test_flags=(--build-system native --disable-xctest --enable-swift-testing)
test_flags+=(-Xcc "-I$package/Shims" -Xlinker "-L$package/.build/shims")

for part in SWT_NO_EXIT_TESTS SWT_NO_PROCESS_SPAWNING SWT_NO_INTEROP; do
    test_flags+=(-Xswiftc "-D$part" -Xcc "-D$part")
done

size() {
    stat -f %z "$1"
}

build() {
    local cpu=$1
    local sdk=$cpu-swift-linux-musl
    local out=$package/.build/linux/$cpu
    local product=$package/.build/out/Products/Release-staticlinux-$cpu/hangar-session

    echo "== hangar-session for $cpu"

    swift build -c release --swift-sdk "$sdk" --product hangar-session

    [ -f "$product" ] || fail "the build left no program at $product"

    mkdir -p "$out"
    cp "$product" "$out/hangar-session.debug"
    "$TOOLCHAIN/usr/bin/llvm-objcopy" --strip-all "$product" "$out/hangar-session"
    gzip -9 -c "$out/hangar-session" > "$out/hangar-session.gz"

    file "$out/hangar-session"
    echo "as linked: $(size "$out/hangar-session.debug") bytes"
    echo "stripped:  $(size "$out/hangar-session") bytes"
    echo "gzipped:   $(size "$out/hangar-session.gz") bytes"

    if [ $tests = yes ]; then
        build_tests "$cpu" "$sdk" "$out"
    fi
}

build_tests() {
    local cpu=$1 sdk=$2 out=$3
    local product=$package/.build/$sdk/debug/HangarSessionPackagePackageTests.xctest

    echo "== the tests for $cpu"

    mkdir -p "$package/.build/shims"
    "$TOOLCHAIN/usr/bin/llvm-ar" rcs "$package/.build/shims/lib_TestingInterop.a"

    swift build -c debug --build-tests --swift-sdk "$sdk" "${test_flags[@]}"

    [ -f "$product" ] || fail "the build left no tests at $product"

    "$TOOLCHAIN/usr/bin/llvm-objcopy" --strip-debug "$product" "$out/hangar-session-tests"

    file "$out/hangar-session-tests"
    echo "tests:     $(size "$out/hangar-session-tests") bytes"
}

for cpu in "${cpus[@]}"; do
    build "$cpu"
done

echo "SwiftTerm at $ours"
