#!/bin/bash
#
# Builds hangar-session for Linux, on a Mac: one static program for each CPU.
#
#   HangarRelay/build.sh [x86_64|aarch64|all] [--tests]
#
# What comes out is in HangarRelay/.build/linux/<cpu>/:
#
#   hangar-session          the program, without its debug information
#   hangar-session.gz       the same, compressed
#   hangar-session.debug    the program as it was linked
#   hangar-session-tests    with --tests: the session side's tests, to run on Linux
#
# It needs the swift.org toolchain of Xcode's Swift version under
# ~/Library/Developer/Toolchains, because Xcode's own cannot use the static Linux SDK,
# and that version's SDK. docs/server-research.md, section 12.8, says where both come
# from and why each flag below is there.
#
# Xcode builds the same package for the app, so the library and its tests are the same
# code with the same settings in both builds. What is still said twice is compared: the
# Swift version, the Swift settings of Xcode's `hangar-session` target, which compiles
# HangarSession/ as the package's program does here through its link, and the revisions
# of the packages, which Xcode resolves into its own Package.resolved. The script stops
# when one of them differs, so that the two builds cannot drift apart unnoticed.
#
# It sets HANGAR_LINUX_BUILD, which gives the package the program as a target of its
# own and Swift Testing as a package (Package.swift says why).

set -euo pipefail

SWIFT_VERSION=6.4.2
TOOLCHAIN="$HOME/Library/Developer/Toolchains/swift-$SWIFT_VERSION-RELEASE.xctoolchain"
SDK="swift-$SWIFT_VERSION-RELEASE_static-linux"

# The tool's Swift settings in Xcode's project, which Package.swift is written for.
SETTINGS='"SWIFT_APPROACHABLE_CONCURRENCY":"YES"
"SWIFT_DEFAULT_ACTOR_ISOLATION":"MainActor"
"SWIFT_UPCOMING_FEATURE_MEMBER_IMPORT_VISIBILITY":"YES"
"SWIFT_VERSION":"5.0"'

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

# Listed whole first: a search that stops at its first find would end the listing
# early, which counts as a failure here.
sdks=$(swift sdk list)

case $sdks in
*"$SDK"*) ;;
*) fail "the static Linux SDK $SDK is not installed (swift sdk install, as section 12.8 has it)" ;;
esac

# What the package repeats, compared with where it is said first.

xcodes_swift=$(xcrun swift --version 2>&1 | sed -n 's/.*Apple Swift version \([0-9.]*\).*/\1/p' | head -1)

[ "$xcodes_swift" = "$SWIFT_VERSION" ] ||
    fail "Xcode's Swift is $xcodes_swift and this script builds with $SWIFT_VERSION: SWIFT_VERSION here, the toolchain, the SDK and swift-testing in Package.swift follow Xcode's"

grep -q "swift-testing\", exact: \"$SWIFT_VERSION\"" "$package/Package.swift" ||
    fail "swift-testing in Package.swift is not at $SWIFT_VERSION"

# The tool's target in the project's file, from its name to the end of the targets.
project="$repository/Hangar.xcodeproj/project.xcproj"
projects=$(sed -n '/"name": "hangar-session"/,/^  \],/p' "$project" | { grep '"SWIFT_' || true; } | tr -d ' ,' | sort)

[ "$projects" = "$SETTINGS" ] ||
    fail "the Swift settings of hangar-session in project.xcproj are no longer the ones Package.swift repeats: $(echo "$projects" | tr '\n' ' ')"

# One revision of every package the app and this program both use: SwiftTerm, and what
# comes with it.

pins() {
    awk -F'"' '/"identity"/ { identity = $4 } /"revision"/ { print identity, $4 }' "$1" | LC_ALL=C sort
}

resolved="$repository/Hangar.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
differing=$(LC_ALL=C join <(pins "$resolved") <(pins "$package/Package.resolved") | awk '$2 != $3 { print $1 }' | tr '\n' ' ')

[ -z "$differing" ] ||
    fail "Xcode's Package.resolved and the package's name other revisions of: $differing"

# Package.swift takes SwiftTerm from a branch, as the app does: which revision that is,
# is in each Package.resolved, and has to be in both.
ours=$(pins "$package/Package.resolved" | sed -n 's/^swiftterm //p')
xcodes=$(pins "$resolved" | sed -n 's/^swiftterm //p')

[ -n "$ours" ] && [ "$ours" = "$xcodes" ] ||
    fail "SwiftTerm is at '$ours' in the package's Package.resolved and at '$xcodes' in Xcode's"

# The program as a target of its own, and Swift Testing as a package.
export HANGAR_LINUX_BUILD=1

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
    local product=$package/.build/$sdk/debug/HangarRelayPackageTests.xctest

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
