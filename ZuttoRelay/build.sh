#!/bin/bash
#
# Builds zutto-session for Linux, on a Mac or on Linux: one static program for each CPU.
#
#   ZuttoRelay/build.sh [x86_64|aarch64|all] [--tests]
#   ZuttoRelay/build.sh --check-xcode
#   ZuttoRelay/build.sh --check-ios
#   ZuttoRelay/build.sh --check-project
#
# What comes out is in ZuttoRelay/.build/linux/<cpu>/:
#
#   zutto-session          the program, without its debug information
#   zutto-session.gz       the same, compressed
#   zutto-session.debug    the program as it was linked
#   zutto-session-tests    with --tests: the session side's tests, to run on Linux
#
# It needs the swift.org toolchain of SWIFT_VERSION (below), because Xcode's own cannot
# use the static Linux SDK, and that version's SDK. The toolchain is the folder TOOLCHAIN
# names, the one with `usr` in it, and without it the one of that version under
# ~/Library/Developer/Toolchains, where the installer puts it on a Mac. It is Xcode's
# Swift version, but for the time being a newer one than Xcode 27.2's
# (OLDER_XCODES_SWIFT, below).
#
# Xcode builds the same package for the app, so the library and its tests are the same
# code with the same settings in both builds. What is still said twice is compared: the
# Swift version, the Swift settings of Xcode's `zutto-session` target, which compiles
# ZuttoSession/ as the package's program does here through its link, and the revisions
# of the packages, which Xcode resolves into its own Package.resolved. The script stops
# when one of them differs, so that the two builds cannot drift apart unnoticed. Linux has
# no Xcode to ask for its Swift: a build there leaves that one out, and --check-xcode,
# which compares it and builds nothing, is run on a Mac beside it, as release.yml does.
#
# On a Mac it first looks through the targets that have to build for iOS too
# (IOS_TARGETS, below) for what their rules forbid, and builds them for iOS, with Xcode's
# Swift and its iOS SDK: nothing else builds them for iOS, and neither a build for the
# Mac nor one for Linux finds what only iOS lacks. Where Xcode has no iOS SDK it looks
# through them all the same, says that the builds were left out, and builds for Linux.
# --check-ios does that alone, on a Mac, and fails without the SDK.
#
# --check-project makes the comparisons with the project's file and reads what the
# program is built with, and nothing else: it needs neither Xcode nor a toolchain, on a
# Mac or on Linux.
#
# It sets ZUTTO_LINUX_BUILD, which gives the package the program as a target of its
# own and Swift Testing as a package (Package.swift says why), and ZUTTO_AGENT_NUMBER,
# Zutto Agent's build number (the CURRENT_PROJECT_VERSION of its target in the
# project), which the program is built with: it stops when there is none, or it is 0;
# ZUTTO_AGENT_VERSION, the project's MARKETING_VERSION, which it prints; and
# SWIFTTERM_BUILD_TAG, the tag Package.swift takes SwiftTerm at.

set -euo pipefail

SWIFT_VERSION=6.4.4

# For the time being: the one other Swift that Xcode may have, 27.2's. Up to 6.4.3
# Foundation on Linux loses 4 KB each time it reads an empty file
# (https://github.com/swiftlang/swift-foundation/issues/2304), as the agent does many
# times a second under /proc. This and its check below go once every Xcode that builds
# Zutto, release.yml's too, has SWIFT_VERSION.
OLDER_XCODES_SWIFT=6.4.2

# What an app for iOS links too (Package.swift): what both ends say, what an app that
# shows sessions does below its screens, and a message to a phone, sealed and opened.
IOS_TARGETS="ZuttoProtocol ZuttoClient ZuttoPush"

# The modules a file of each may import, and no other: ZuttoClient has the system's
# log and what both ends say beside ZuttoProtocol's three, and never the session side.
# ZuttoPush has none of Zutto's, and its cryptography from one file for each system
# (ios_exports).
ios_imports() {
    case $1 in
    ZuttoProtocol) echo "Foundation Synchronization SwiftTerm" ;;
    ZuttoClient) echo "Foundation Synchronization SwiftTerm os ZuttoProtocol" ;;
    ZuttoPush) echo "Foundation" ;;
    esac
}

# The files of each that hand a module to every other, and the module, as a pattern of
# the search's lines: what a system has in the place of another's is named in one file,
# in a folder the other systems' builds leave out. None for a target without such files.
ios_exports() {
    case $1 in
    ZuttoPush) echo '(Apple/Cryptography\+Exported\.swift:[0-9]+:@_exported import CryptoKit|Linux/Cryptography\+Exported\.swift:[0-9]+:@_exported import Crypto)' ;;
    *) echo 'none' ;;
    esac
}

TOOLCHAIN=${TOOLCHAIN:-"$HOME/Library/Developer/Toolchains/swift-$SWIFT_VERSION-RELEASE.xctoolchain"}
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

# Xcode's Swift, compared with the one this builds with.
check_xcode() {
    local xcodes_swift
    xcodes_swift=$(xcrun swift --version 2>&1 | sed -n 's/.*Apple Swift version \([0-9.]*\).*/\1/p' | head -1)

    case $xcodes_swift in
    "$SWIFT_VERSION") ;;
    "$OLDER_XCODES_SWIFT") echo "build.sh: Xcode's Swift is $xcodes_swift, this builds with $SWIFT_VERSION" ;;
    *) fail "Xcode's Swift is $xcodes_swift and this script builds with $SWIFT_VERSION: SWIFT_VERSION here, the toolchain, the SDK and swift-testing in Package.swift follow Xcode's" ;;
    esac
}

# Whether Xcode has an iOS SDK.
has_ios_sdk() {
    xcrun --sdk iphoneos --show-sdk-path > /dev/null 2>&1
}

# What no compiler holds of the rule of a target that an app for iOS links, looked for
# as text in its files: an `#if`, and a module other than those it may import, whatever
# attributes the import has. So AppKit is found on a Mac, where it would build, and the
# session side in ZuttoClient by its name, before anything is built.
check_ios_text() {
    local target=$1
    local sources=$package/Sources/$target
    local modules found

    modules=$(ios_imports "$target")

    [ -n "$modules" ] ||
        fail "$target has no list of the modules it may import (ios_imports)"

    found=$(grep -rnE --include='*.swift' '^[[:space:]]*#(if|elseif|else|endif)' "$sources" || true)

    [ -z "$found" ] ||
        fail "$target may have no #if: $found"

    found=$(grep -rnE --include='*.swift' '^[[:space:]]*(@[A-Za-z_]+(\([^)]*\))?[[:space:]]+)*((public|package|internal|fileprivate|private)[[:space:]]+)?import[[:space:]]' "$sources" |
        grep -vE ":[[:space:]]*import (${modules// /|})[[:space:]]*\$" |
        grep -vE "/$(ios_exports "$target")\$" || true)

    [ -z "$found" ] ||
        fail "$target imports ${modules// /, } alone: $found"
}

# A target that an app for iOS links, built for iOS with Xcode's Swift, into a folder
# of its own. It keeps to the versions in Package.resolved: resolved anew on a Mac, the
# package would lose the pins that only the Linux build has. It is the package as Xcode
# has it, not the one for Linux, whatever the caller exported, but for one thing:
# ZUTTO_WARNINGS_FAIL has the manifest make a warning in ZuttoClient an error, so that
# what its complete concurrency checking finds fails here and is not only said.
build_for_ios() {
    local target=$1

    echo "== $target for iOS"

    env -u ZUTTO_LINUX_BUILD -u SWIFTTERM_EXCLUDE_APPLE ZUTTO_WARNINGS_FAIL=1 \
        xcrun swift build \
        --only-use-versions-from-resolved-file \
        --package-path "$package" \
        --scratch-path "$package/.build/ios" \
        --target "$target" \
        --triple arm64-apple-ios27.0 \
        --sdk "$(xcrun --sdk iphoneos --show-sdk-path)" ||
        fail "$target does not build for iOS"
}

# The text search in every target that an app for iOS links, which needs no SDK.
check_ios_texts() {
    local target

    for target in $IOS_TARGETS; do
        check_ios_text "$target"
    done
}

# Every target that an app for iOS links, built for iOS.
build_all_for_ios() {
    local target

    for target in $IOS_TARGETS; do
        build_for_ios "$target"
    done
}

# Every target that an app for iOS links: first the text search in each, then the
# builds.
check_ios() {
    [ "$(uname -s)" = Darwin ] ||
        fail "--check-ios needs a Mac: Xcode's Swift and its iOS SDK build $IOS_TARGETS for iOS"

    check_ios_texts

    has_ios_sdk ||
        fail "Xcode has no iOS SDK, which $IOS_TARGETS are built with"

    build_all_for_ios
}

project="$repository/Zutto.xcodeproj/project.xcproj"

# One target's block in the project's file, from the line with its name to the brace
# that closes it, and nothing of another target: where the target stands among the
# others, and what stands after it, changes nothing.
target_block() {
    sed -n "/^      \"name\": \"$1\",\$/,/^    }/p" "$project"
}

# The revision of every package a Package.resolved names.
pins() {
    awk -F'"' '/"identity"/ { identity = $4 } /"revision"/ { print identity, $4 }' "$1" | LC_ALL=C sort
}

# What the package repeats, compared with where it is said first: the project's file
# and Xcode's Package.resolved. It needs neither Xcode nor a toolchain.
compare_with_project() {
    grep -q "swift-testing\", exact: \"$SWIFT_VERSION\"" "$package/Package.swift" ||
        fail "swift-testing in Package.swift is not at $SWIFT_VERSION"

    # The tool's target in the project's file, and that target alone.
    projects=$(target_block zutto-session | { grep '"SWIFT_' || true; } | tr -d ' ,' | sort)

    [ "$projects" = "$SETTINGS" ] ||
        fail "the Swift settings of zutto-session in project.xcproj are no longer the ones Package.swift repeats: $(echo "$projects" | tr '\n' ' ')"

    # One revision of every package the app and this program both use: SwiftTerm, and what
    # comes with it.

    resolved="$repository/Zutto.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
    differing=$(LC_ALL=C join <(pins "$resolved") <(pins "$package/Package.resolved") | awk '$2 != $3 { print $1 }' | tr '\n' ' ')

    [ -z "$differing" ] ||
        fail "Xcode's Package.resolved and the package's name other revisions of: $differing"

    # Package.swift takes SwiftTerm at a tag, as the app does: which revision that is,
    # is in each Package.resolved, and has to be in both.
    ours=$(pins "$package/Package.resolved" | sed -n 's/^swiftterm //p')
    xcodes=$(pins "$resolved" | sed -n 's/^swiftterm //p')

    [ -n "$ours" ] && [ "$ours" = "$xcodes" ] ||
        fail "SwiftTerm is at '$ours' in the package's Package.resolved and at '$xcodes' in Xcode's"

    # The engine of the app for iOS takes SwiftTerm too, for its terminal's view: at the
    # same tag and the same revision, as the two packages are one in every build.
    engine="$repository/ZuttoEngine"

    [ -f "$engine/Package.swift" ] && [ -f "$engine/Package.resolved" ] ||
        fail "ZuttoEngine/Package.swift or its Package.resolved is missing: the engine takes SwiftTerm where this package does, and the two are compared"

    tag=$(sed -n 's/.*\/SwiftTerm", exact: "\([^"]*\)".*/\1/p' "$package/Package.swift")
    engines_tag=$(sed -n 's/.*\/SwiftTerm", exact: "\([^"]*\)".*/\1/p' "$engine/Package.swift")
    engines=$(pins "$engine/Package.resolved" | sed -n 's/^swiftterm //p')

    [ -n "$tag" ] && [ "$tag" = "$engines_tag" ] && [ "$ours" = "$engines" ] ||
        fail "SwiftTerm is at '$tag' ($ours) in Package.swift and at '$engines_tag' ($engines) in ZuttoEngine's"
}

# What the program for Linux is built with, read from the project's file and from
# Package.swift, and exported for the manifest and for SwiftTerm's build.
read_numbers() {
    # Zutto Agent's build number, from its target in the project's file, and from that
    # target alone, so that a target without one never has the next target's read in its
    # place: the agent the program is orders by it against another (`AgentOrder`), so a
    # build without one, or with 0, would never take a catalog over.
    agent_number=$(target_block "Zutto Agent" |
        sed -n 's/^ *"CURRENT_PROJECT_VERSION": "\([0-9]*\)",$/\1/p' | head -1)

    [ -n "$agent_number" ] && [ "$agent_number" -gt 0 ] ||
        fail "Zutto Agent's CURRENT_PROJECT_VERSION in project.xcproj is missing or 0: '$agent_number'"

    export ZUTTO_AGENT_NUMBER=$agent_number

    # Zutto's version, the project's own MARKETING_VERSION, which `zutto-session --version`
    # prints beside the number. Digits and dots alone, as the C target makes it a text.
    agent_version=$(sed -n 's/^    "MARKETING_VERSION": "\([0-9.]*\)",$/\1/p' "$project" | head -1)

    [ -n "$agent_version" ] ||
        fail "the project's MARKETING_VERSION in project.xcproj is missing, or more than digits and dots"

    export ZUTTO_AGENT_VERSION=$agent_version

    # SwiftTerm's tag, the one Package.swift takes it at, told to SwiftTerm's build, which
    # names the emulator after it in a session's `hello`. That build asks git for the tag,
    # and on a Mac git is Xcode's, which does not run where the program is built: SwiftPM
    # hands that build this toolchain as DEVELOPER_DIR, and the tests' build not. So the
    # program named the emulator without the tag, and other than its tests and a program
    # built on Linux do.
    swiftterm_tag=$(sed -n 's/.*\/SwiftTerm", exact: "\([^"]*\)".*/\1/p' "$package/Package.swift")

    [ -n "$swiftterm_tag" ] ||
        fail "Package.swift takes SwiftTerm at no exact tag"

    export SWIFTTERM_BUILD_TAG=$swiftterm_tag
}

# --check-project: both of them alone, and what was read. It builds nothing and runs
# anywhere, so that a change to the project's file is checked without a Mac, and before
# a tag is pushed.
check_project() {
    compare_with_project
    read_numbers

    echo "build.sh: project.xcproj and the package agree: the Swift settings of zutto-session, and the revisions of the packages both name, SwiftTerm at $ours"
    echo "build.sh: Zutto $ZUTTO_AGENT_VERSION, Zutto Agent's build $ZUTTO_AGENT_NUMBER, SwiftTerm $SWIFTTERM_BUILD_TAG"
}

# What was asked for.

cpus=()
tests=no

for word in "$@"; do
    case $word in
    x86_64 | aarch64) cpus+=("$word") ;;
    all) cpus=(x86_64 aarch64) ;;
    --tests) tests=yes ;;
    --check-xcode)
        check_xcode
        exit 0
        ;;
    --check-ios)
        check_ios
        exit 0
        ;;
    --check-project)
        check_project
        exit 0
        ;;
    *) fail "usage: build.sh [x86_64|aarch64|all] [--tests], build.sh --check-xcode, build.sh --check-ios, or build.sh --check-project" ;;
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

toolchains_swift=$(swift --version 2>&1)

case $toolchains_swift in
*"swift-$SWIFT_VERSION-RELEASE"*) ;;
*) fail "the toolchain at $TOOLCHAIN is not swift.org's $SWIFT_VERSION: $toolchains_swift" ;;
esac

# Listed whole first: a search that stops at its first find would end the listing
# early, which counts as a failure here.
sdks=$(swift sdk list)

case $sdks in
*"$SDK"*) ;;
*) fail "the static Linux SDK $SDK is not installed (swift sdk install)" ;;
esac

# What the package repeats, compared with where it is said first.

if [ "$(uname -s)" = Darwin ]; then
    check_xcode
else
    echo "build.sh: no Xcode here to compare Swift $SWIFT_VERSION with (build.sh --check-xcode, on a Mac)"
fi

compare_with_project

# What an app for iOS links still keeps to its rules and builds for iOS: on a Mac, once
# the package is known to be the one Xcode has, and before anything here makes it the
# one for Linux. A Mac whose Xcode has no iOS SDK looks through the files, which needs
# none, and builds for Linux all the same.
if [ "$(uname -s)" = Darwin ]; then
    check_ios_texts

    if has_ios_sdk; then
        build_all_for_ios
    else
        echo "build.sh: WARNING: Xcode has no iOS SDK here, so $IOS_TARGETS were NOT built for iOS (build.sh --check-ios, on a Mac that has it)" >&2
    fi
fi

read_numbers

# The program as a target of its own, and Swift Testing as a package.
export ZUTTO_LINUX_BUILD=1

# SwiftTerm's manifest, run on a Mac, would add its views for Apple's systems.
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
    wc -c < "$1" | tr -d ' '
}

build() {
    local cpu=$1
    local sdk=$cpu-swift-linux-musl
    local out=$package/.build/linux/$cpu
    local product=$package/.build/out/Products/Release-staticlinux-$cpu/zutto-session

    echo "== zutto-session $ZUTTO_AGENT_VERSION for $cpu, Zutto Agent's build $ZUTTO_AGENT_NUMBER"

    swift build -c release --swift-sdk "$sdk" --product zutto-session

    [ -f "$product" ] || fail "the build left no program at $product"

    mkdir -p "$out"
    cp "$product" "$out/zutto-session.debug"
    "$TOOLCHAIN/usr/bin/llvm-objcopy" --strip-all "$product" "$out/zutto-session"
    gzip -9 -c "$out/zutto-session" > "$out/zutto-session.gz"

    file "$out/zutto-session"
    echo "as linked: $(size "$out/zutto-session.debug") bytes"
    echo "stripped:  $(size "$out/zutto-session") bytes"
    echo "gzipped:   $(size "$out/zutto-session.gz") bytes"

    if [ $tests = yes ]; then
        build_tests "$cpu" "$sdk" "$out"
    fi
}

build_tests() {
    local cpu=$1 sdk=$2 out=$3
    local product=$package/.build/$sdk/debug/ZuttoRelayPackageTests.xctest

    echo "== the tests for $cpu"

    mkdir -p "$package/.build/shims"
    "$TOOLCHAIN/usr/bin/llvm-ar" rcs "$package/.build/shims/lib_TestingInterop.a"

    swift build -c debug --build-tests --swift-sdk "$sdk" "${test_flags[@]}"

    [ -f "$product" ] || fail "the build left no tests at $product"

    "$TOOLCHAIN/usr/bin/llvm-objcopy" --strip-debug "$product" "$out/zutto-session-tests"

    file "$out/zutto-session-tests"
    echo "tests:     $(size "$out/zutto-session-tests") bytes"
}

for cpu in "${cpus[@]}"; do
    build "$cpu"
done

echo "SwiftTerm at $ours"
