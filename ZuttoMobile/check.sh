#!/bin/bash
#
# Checks Zutto's app for iOS, for a person and for GitHub alike (ios.yml).
#
#   ZuttoMobile/check.sh [--text] [--simulator-if-any]
#
# It has four parts, and stops at the first thing that is wrong:
#
#   1. Without Xcode, on a Mac or on Linux: the rules of the app and of its SSH package,
#      ZuttoSSH, that no build holds, looked for as text in their files; what build.sh
#      reads of the project's file and compares with the package (build.sh
#      --check-project); what the project says of the app's own target; and that the
#      project's Package.resolved names every package of ZuttoSSH at the revision the
#      package's own names. It then says what the app is built as: the version, the
#      app's build number, and the catalog versions and the least Linux agent it is
#      compiled with, which decide whether it works with the Zutto on a machine.
#   2. Builds ZuttoSSH for the Mac, a warning in it being an error, and runs all of its
#      tests there: those against a server inside the test, and those against the
#      Mac's own /usr/sbin/sshd, which each test starts as the current user on a free
#      port of 127.0.0.1 with a configuration, host key and authorized_keys of its own
#      in a temporary folder, and ends. Only a Mac can run the latter.
#   3. Builds the app, Debug, and runs its tests and ZuttoSSH's in a Simulator, where
#      the package's tests against a server inside the test run and those against sshd
#      do not, as the Simulator starts no program; then reads from the built app that it
#      says the project's version, its own build number, the Debug identifier and this
#      checkout's commit.
#   4. Compiles the app for an iPhone, Release and unsigned, and reads the same from it.
#
# --text makes the first part alone. --simulator-if-any leaves the third part out
# where Xcode has no iPhone Simulator of iOS 27 or later, and says so, on GitHub as a
# warning on the run; without it that is an error.
#
# ZUTTO_IOS_SIMULATOR says the Simulator to use, by its name or its id as `xcrun simctl
# list devices` has them, and is the only way to one that is started already, which may
# have somebody's build in it; without it the first iPhone of the newest iOS that is
# shut down is taken. ZUTTO_IOS_BUILD is the folder to build in, .build/ZuttoMobile in
# the repository without it. ZUTTO_SSH_RUNS says how often the package's test of a
# server that renews its keys is run on the Mac, once without it.
#
# Nothing is signed with an identity and no account is needed: in the Simulator the app
# is signed to run locally, which its tests need, and for an iPhone it is only compiled.

set -euo pipefail

repository=$(cd "$(dirname "$0")/.." && pwd)

# Everything below names the repository's files from its top, so that no search has to
# take the folder's own path, whatever it has in it, out of what it found.
cd "$repository"

project=Zutto.xcodeproj/project.xcproj
schemes=Zutto.xcodeproj/xcshareddata/xcschemes

# The app's code and its tests'.
app=ZuttoMobile
tests=ZuttoMobileTests

# The app's SSH package, the only place that knows an SSH library.
ssh=ZuttoSSH

fail() {
    echo "check.sh: $1" >&2
    exit 1
}

text_only=no
simulator_if_any=no

for word in "$@"; do
    case $word in
    --text) text_only=yes ;;
    --simulator-if-any) simulator_if_any=yes ;;
    *) fail "usage: check.sh [--text] [--simulator-if-any]" ;;
    esac
done

# 1. Without Xcode.

# The lines of the Swift files in these folders that match, each with its file and its
# number, or nothing. A search that could not be made stops the script: it is called
# where its status counts, never inside another command's arguments.
found_in() {
    local pattern=$1 status=0
    shift

    grep -rnE --include='*.swift' "$pattern" "$@" || status=$?

    [ $status -le 1 ] ||
        fail "the search for '$pattern' in $* could not be made"
}

# Stops when a search found something.
refuse() {
    local rule=$1 found=$2

    [ -z "$found" ] ||
        fail "$rule:
$found"
}

check_text() {
    local found files status

    [ -d "$app" ] && [ -d "$tests" ] ||
        fail "$app and $tests are not both in $repository"

    # The app speaks SSH through one library of its own, which alone may name NIO, a
    # whole module of it or one declaration (`import struct NIOCore.ByteBuffer`).
    found=$(found_in '^[[:space:]]*(@[A-Za-z_]+(\([^)]*\))?[[:space:]]+)*((public|package|internal|fileprivate|private)[[:space:]]+)?import[[:space:]]+((struct|class|enum|protocol|typealias|func|let|var)[[:space:]]+)?NIO' "$app" "$tests")
    refuse "no file of the app imports a module of NIO" "$found"

    # The session side and the agent's program do not build for iOS, and the app is a
    # client of them alone.
    found=$(found_in 'ZuttoRelay|ZuttoAgent' "$app" "$tests")
    refuse "the app names neither ZuttoRelay nor ZuttoAgent" "$found"

    # Only the person takes a session from another Zutto, in one place.
    found=$(found_in 'takingBack:[[:space:]]*true' "$app")
    files=$(printf '%s\n' "$found" | sed -n 's/^\([^:]*\):.*/\1/p' | sort -u)

    [ "$(printf '%s' "$files" | grep -c . || true)" -le 1 ] ||
        fail "takingBack: true is written in one file of the app, and is in:
$files"

    # One place keeps things.
    found=$(found_in 'SecItem|SecureEnclave|SecKey' "$app")
    found=$(printf '%s\n' "$found" | grep -v "^$app/Kept/" || true)
    refuse "the keychain and the Secure Enclave are named in $app/Kept alone" "$found"

    found=$(found_in 'UserDefaults|@AppStorage' "$app")
    refuse "the app keeps nothing in the user defaults" "$found"

    # The log is the system's.
    found=$(found_in '(^|[^A-Za-z0-9_])(print|debugPrint|NSLog)\(' "$app")
    refuse "the app prints nothing (Logger)" "$found"

    # A view reads the parts of the state the store hands out, never the whole state:
    # the lines that name it, of the files that import SwiftUI.
    found=$(found_in 'store\.state' "$app")
    files=$(found_in '^[[:space:]]*import[[:space:]]+SwiftUI' "$app")
    files=$(printf '%s\n' "$files" | sed -n 's/^\([^:]*\):.*/\1/p' | sort -u)
    found=$(awk '
        NR == FNR { view[$0] = 1; next }
        { file = $0; sub(/:.*/, "", file) }
        file in view
    ' <(printf '%s\n' "$files") <(printf '%s\n' "$found"))
    refuse "no file that imports SwiftUI names store.state" "$found"
}

# The rules of the SSH package that no build holds, or that hold the build to them.
check_ssh_text() {
    local found

    [ -d "$ssh/Sources/$ssh" ] && [ -d "$ssh/Tests" ] ||
        fail "$ssh is not in $repository"

    # No type of the SSH library or of NIO is in the package's interface: an import
    # that says nothing is internal (InternalImportsByDefault), so the compiler refuses
    # a public declaration that names one. What may be public is what an app has anyway.
    grep -q 'enableUpcomingFeature("InternalImportsByDefault")' "$ssh/Package.swift" ||
        fail "$ssh/Package.swift no longer enables InternalImportsByDefault, which keeps the SSH library's types out of the package's interface"

    found=$(found_in '^[[:space:]]*(@[A-Za-z_]+(\([^)]*\))?[[:space:]]+)*(public|package)[[:space:]]+import[[:space:]]' "$ssh/Sources")
    found=$(printf '%s\n' "$found" | grep -vE ':[[:space:]]*public import CryptoKit[[:space:]]*$' || true)
    refuse "$ssh hands on no module but CryptoKit, whose keys it is handed (public import)" "$found"

    found=$(found_in '@_exported|@_implementationOnly|@testable' "$ssh/Sources")
    refuse "$ssh imports plainly: no @_exported, @_implementationOnly or @testable" "$found"

    found=$(found_in '^[[:space:]]*import[[:space:]]' "$ssh/Sources")
    refuse "every import of $ssh says what it is, internal or public" "$found"

    # It knows nothing of Zutto, and neither do its tests.
    found=$(found_in '^[[:space:]]*(@[A-Za-z_]+(\([^)]*\))?[[:space:]]+)*((public|package|internal|fileprivate|private)[[:space:]]+)?import[[:space:]]+((struct|class|enum|protocol|typealias|func|let|var)[[:space:]]+)?(Zutto(Protocol|Client|Relay|Agent)|SwiftTerm|SwiftUI|UIKit|AppKit)' "$ssh")
    refuse "$ssh knows nothing of Zutto, of a terminal or of a screen" "$found"

    # It says nothing by itself: what went wrong is a value its caller words and logs.
    found=$(found_in '(^|[^A-Za-z0-9_])(print|debugPrint|NSLog|os_log|Logger)\(' "$ssh/Sources")
    refuse "$ssh writes no log and prints nothing" "$found"

    # It has no code for one system alone: it builds for iOS and for the Mac alike.
    found=$(found_in '^[[:space:]]*#(if|elseif|else|endif)' "$ssh/Sources")
    refuse "$ssh's library has no #if" "$found"

    # Every package it names is at an exact version.
    found=$(grep -nE '\.package\(' "$ssh/Package.swift" | grep -vE 'exact: "[0-9][^"]*"' || true)
    refuse "$ssh/Package.swift takes every package at an exact version" "$found"
}

# One target's block in the project's file, as build.sh reads it.
target_block() {
    sed -n "/^      \"name\": \"$1\",\$/,/^    }/p" "$project"
}

# The value of a build setting in a target's block, or nothing.
setting() {
    local target=$1 name=$2

    target_block "$target" | { grep -F "\"$name\": " || true; } | sed 's/^[^:]*: "\(.*\)",$/\1/' | head -1
}

# The names of the project's targets, one a line.
target_names() {
    sed -n '/^  "targets": \[$/,$p' "$project" | sed -n 's/^      "name": "\(.*\)",$/\1/p'
}

# The targets a target depends on, the one that hosts its tests among them, one a line.
dependencies_of() {
    target_block "$1" | awk '
        /"test-host-target": "/ {
            if (match($0, /: "[^"]*"/)) print substr($0, RSTART + 3, RLENGTH - 4)
        }
        /"dependencies": \[/ {
            listed = 1
            sub(/.*"dependencies": \[/, "")
        }
        listed {
            rest = $0

            while (match(rest, /"[^"]*"/)) {
                print substr(rest, RSTART + 1, RLENGTH - 2)
                rest = substr(rest, RSTART + RLENGTH)
            }

            if ($0 ~ /\]/) listed = 0
        }
    '
}

# Whether a target is one of the app for iOS.
is_ios() {
    case $1 in
    ZuttoMobile | ZuttoMobileTests) return 0 ;;
    *) return 1 ;;
    esac
}

# What is wrong with the folders of the project's tree, a line each, or nothing: a
# folder of the app for iOS that is a member of another target, and a file of another
# folder that is a member of a target of the app for iOS. Each entry of the tree is read
# whole, whether it is written on one line or on many.
foreign_members() {
    awk -v names="$(target_names | tr '\n' '|')" '
        function judge(entry,    path, count, list, i, other) {
            if (!match(entry, /"path": "[^"]*"/)) return

            path = substr(entry, RSTART + 9, RLENGTH - 10)

            if (path == "ZuttoMobile" || path == "ZuttoMobileTests") {
                count = split(names, list, "|")

                for (i = 1; i <= count; i++) {
                    other = list[i]

                    if (other != "" && other != path && index(entry, "\"" other "\""))
                        print "the folder " path " has files in the target " other
                }
            } else if (index(entry, "\"ZuttoMobile\"") || index(entry, "\"ZuttoMobileTests\"")) {
                print path " has files in a target of the app for iOS"
            }
        }

        /^  "files": \[$/ { tree = 1; next }
        /^  \],$/ { tree = 0 }
        !tree { next }

        $0 == "    {" { open = 1; entry = ""; next }
        open && /^    \}/ { judge(entry); open = 0; next }
        open { entry = entry " " $0; next }
        /^    \{/ { judge($0) }
    ' "$project"
}

check_project() {
    local versions number name found scheme ids id target other allowed

    ZuttoRelay/build.sh --check-project

    # The app has the project's version, and the release tool refuses a file with two:
    # one line says it, and it is not the app's.
    versions=$(grep -c '"MARKETING_VERSION' "$project" || true)

    [ "$versions" = 1 ] ||
        fail "project.xcproj says MARKETING_VERSION $versions times: once, for the whole project"

    [ -z "$(setting ZuttoMobile MARKETING_VERSION)" ] ||
        fail "the ZuttoMobile target has a MARKETING_VERSION of its own: the app's version is the project's"

    version=$(sed -n 's/^    "MARKETING_VERSION": "\([0-9.]*\)",$/\1/p' "$project" | head -1)

    # The app's own build number, which no other part of Zutto has.
    number=$(setting ZuttoMobile CURRENT_PROJECT_VERSION)

    case $number in
    '' | *[!0-9]* | 0) fail "the ZuttoMobile target's CURRENT_PROJECT_VERSION is missing or no number from 1 up: '$number'" ;;
    esac

    build_number=$number

    # The app has the Mac app's identifiers, a debug build's with `debug` in it, by which
    # the library tells that it reaches the debug agents alone.
    for name in 'PRODUCT_BUNDLE_IDENTIFIER[config=Debug]' 'PRODUCT_BUNDLE_IDENTIFIER[config=Release]'; do
        [ -n "$(setting Zutto "$name")" ] && [ "$(setting ZuttoMobile "$name")" = "$(setting Zutto "$name")" ] ||
            fail "$name of the ZuttoMobile target is '$(setting ZuttoMobile "$name")', and the Mac app's is '$(setting Zutto "$name")': the two apps have the same identifiers"
    done

    debug_identifier=$(setting ZuttoMobile 'PRODUCT_BUNDLE_IDENTIFIER[config=Debug]')
    release_identifier=$(setting ZuttoMobile 'PRODUCT_BUNDLE_IDENTIFIER[config=Release]')

    case .$debug_identifier. in
    *.debug.*) ;;
    *) fail "the Debug identifier of the ZuttoMobile target, '$debug_identifier', has no part 'debug': a Debug build would reach the person's agents" ;;
    esac

    case .$release_identifier. in
    *.debug.*) fail "the Release identifier of the ZuttoMobile target, '$release_identifier', has a part 'debug': a Release build would reach the debug agents" ;;
    esac

    # Two apps with one identifier must never be offered on one system: the app is for
    # the iPhone, and for no Mac and no Vision Pro that would run an iPhone's app.
    for name in SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD SUPPORTS_MACCATALYST SUPPORTS_XR_DESIGNED_FOR_IPHONE_IPAD; do
        [ "$(setting ZuttoMobile "$name")" = NO ] ||
            fail "$name of the ZuttoMobile target is '$(setting ZuttoMobile "$name")', not NO: the iOS app has the Mac app's identifiers, and is offered on the iPhone alone"
    done

    # Shared code comes from the two libraries that build for iOS: no product that does
    # not, no file of another folder, and no target of the Mac's.
    for name in ZuttoMobile ZuttoMobileTests; do
        found=$(target_block "$name" | grep -E '"product-name": "(ZuttoRelay|ZuttoAgent)' || true)

        [ -z "$found" ] ||
            fail "the $name target links what does not build for iOS:
$found"
    done

    # The app links the SSH package, and nothing of the Mac's does.
    target_block ZuttoMobile | grep -q "\"product-name\": \"$ssh\"" ||
        fail "the ZuttoMobile target does not link $ssh"

    while IFS= read -r target; do
        is_ios "$target" || ! target_block "$target" | grep -q "\"product-name\": \"$ssh" ||
            fail "the $target target links $ssh, which is the app for iOS's alone"
    done <<< "$(target_names)"

    grep -qF "{ \"path\": \"$ssh\" }" "$project" ||
        fail "$ssh is not in the project's tree as { \"path\": \"$ssh\" }: only a package in the tree has its tests in a scheme"

    check_pins

    found=$(foreign_members)

    [ -z "$found" ] ||
        fail "the app for iOS and the other targets share no folder and no file, and in project.xcproj:
$found"

    while IFS= read -r target; do
        while IFS= read -r other; do
            [ -n "$other" ] || continue

            if is_ios "$target"; then
                is_ios "$other" ||
                    fail "the $target target depends on $other: the targets of the app for iOS depend on nothing of the Mac's"
            else
                ! is_ios "$other" ||
                    fail "the $target target depends on $other: no target of the Mac's depends on the app for iOS"
            fi
        done <<< "$(dependencies_of "$target")"
    done <<< "$(target_names)"

    # The app's schemes build the app and its tests alone, and gather no code coverage.
    ids=$(target_block ZuttoMobile | sed -n 's/^      "id": "\(.*\)",$/\1/p')
    ids="$ids $(target_block ZuttoMobileTests | sed -n 's/^      "id": "\(.*\)",$/\1/p')"

    for scheme in "$schemes/ZuttoMobile.xcscheme" "$schemes/ZuttoMobile (Release).xcscheme"; do
        [ -f "$scheme" ] ||
            fail "there is no scheme $(basename "$scheme")"

        # Every reference, wherever on its line it is written. The scheme with the
        # tests has the SSH package's too, which the package's own name stands for.
        allowed=$ids

        if [ "$scheme" = "$schemes/ZuttoMobile.xcscheme" ]; then
            allowed="$ids ${ssh}Tests"

            grep -qE "BlueprintIdentifier[[:space:]]*=[[:space:]]*\"${ssh}Tests\"" "$scheme" ||
                fail "the scheme ZuttoMobile does not run ${ssh}Tests, the SSH package's tests"
        fi

        for id in $({ grep -oE 'BlueprintIdentifier[[:space:]]*=[[:space:]]*"[^"]*"' "$scheme" || true; } | sed 's/.*"\(.*\)"$/\1/' | sort -u); do
            case " $allowed " in
            *" $id "*) ;;
            *) fail "the scheme $(basename "$scheme") builds $id, which is none of: $allowed" ;;
            esac
        done

        ! grep -qE 'codeCoverageEnabled[[:space:]]*=[[:space:]]*"YES"|shouldAutocreateTestPlan' "$scheme" ||
            fail "the scheme $(basename "$scheme") gathers code coverage, or has a test plan made for it"
    done

    # No scheme of the Mac's builds the SSH package.
    for scheme in "$schemes"/*.xcscheme; do
        case $(basename "$scheme") in
        ZuttoMobile*) ;;
        *)
            ! grep -q "$ssh" "$scheme" ||
                fail "the scheme $(basename "$scheme") names $ssh, which only the schemes of the app for iOS build"
            ;;
        esac
    done
}

# The revision of every package a Package.resolved names.
pins() {
    awk -F'"' '/"identity"/ { identity = $4 } /"revision"/ { print identity, $4 }' "$1" | LC_ALL=C sort
}

# The version of every package a Package.resolved names.
pinned_versions() {
    awk -F'"' '/"identity"/ { identity = $4 } /"version" :/ { print identity, $4 }' "$1" | LC_ALL=C sort
}

# A release archives the Mac app with automatic resolution off, and Xcode resolves one
# graph for the whole project: so the project's Package.resolved has to name every
# package the SSH package brings, at the revision the package's own Package.resolved
# names, which is the one its tests ran with. And both have to be at the versions the
# manifest names, so that a version changed there alone, or in one file alone, is seen
# here and not at the next release.
check_pins() {
    local resolved=Zutto.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved
    local missing differing named name version file

    [ -f "$ssh/Package.resolved" ] ||
        fail "$ssh/Package.resolved is missing: the package's pins are committed"

    missing=$(LC_ALL=C join -v 1 <(pins "$ssh/Package.resolved") <(pins "$resolved") | awk '{ print $1 }' | tr '\n' ' ')

    [ -z "$missing" ] ||
        fail "Xcode's Package.resolved lacks what $ssh brings, which a release cannot resolve: $missing"

    differing=$(LC_ALL=C join <(pins "$ssh/Package.resolved") <(pins "$resolved") | awk '$2 != $3 { print $1 }' | tr '\n' ' ')

    [ -z "$differing" ] ||
        fail "Xcode's Package.resolved and $ssh's name other revisions of: $differing"

    named=$(sed -n 's|.*\.package(url: "https://[^"]*/\([^/"]*\)\.git", exact: "\([^"]*\)").*|\1 \2|p' "$ssh/Package.swift")

    [ -n "$named" ] ||
        fail "$ssh/Package.swift names no package at an exact version that can be read"

    while read -r name version; do
        for file in "$ssh/Package.resolved" "$resolved"; do
            pinned_versions "$file" | grep -qxF "$name $version" ||
                fail "$ssh/Package.swift takes $name at $version, and $file has it at '$(pinned_versions "$file" | sed -n "s/^$name //p")': resolve both again"
        done
    done <<< "$named"

    ssh_pins=$(pins "$ssh/Package.resolved" | wc -l | tr -d ' ')
}

# What the app is compiled with, which decides whether it works with the Zutto on a
# machine: read from the libraries' source, as text.
say_what_it_is() {
    local sources=ZuttoRelay/Sources
    local catalog least_catalog least_agent commit

    catalog=$(sed -n 's/.*static let current = CatalogVersion(version: \([0-9]*\), minVersion: \([0-9]*\)).*/\1/p' \
        "$sources/ZuttoProtocol/Daemon/Catalog/CatalogVersion.swift")
    least_catalog=$(sed -n 's/.*static let current = CatalogVersion(version: \([0-9]*\), minVersion: \([0-9]*\)).*/\2/p' \
        "$sources/ZuttoProtocol/Daemon/Catalog/CatalogVersion.swift")
    least_agent=$(sed -n 's/^ *static let least = \([0-9]*\)$/\1/p' "$sources/ZuttoClient/Catalog/LinuxAgent.swift")

    [ -n "$catalog" ] && [ -n "$least_catalog" ] && [ -n "$least_agent" ] ||
        fail "the catalog versions ('$catalog', '$least_catalog') or the least Linux agent ('$least_agent') cannot be read from the libraries' source"

    commit=$(expected_commit)

    echo "check.sh: Zutto $version for iOS, build $build_number, from ${commit:-no checkout}"
    echo "check.sh: it speaks catalog version $catalog, $least_catalog at least, and takes a Linux agent from build $least_agent"
    echo "check.sh: a Debug build is $debug_identifier and reaches the debug agents, a Release build is $release_identifier and reaches the person's"
    echo "check.sh: $ssh's $ssh_pins packages are in Xcode's Package.resolved at the package's own revisions"
}

# What commit.sh writes into an app built from this checkout now, by the same steps.
expected_commit() {
    local commit= prefix

    if prefix=$(git rev-parse --show-prefix 2> /dev/null) && [ -z "$prefix" ]; then
        commit=$(git rev-parse --short=8 HEAD 2> /dev/null) || commit=

        if [ -n "$commit" ] && [ -n "$(git --no-optional-locks status --porcelain 2> /dev/null)" ]; then
            commit="$commit+"
        fi
    fi

    echo "$commit"
}

check_text
check_ssh_text
check_project
say_what_it_is

if [ $text_only = yes ]; then
    echo "check.sh: the text and the project's file are as they have to be; nothing was built (--text)"
    exit 0
fi

# 2 to 4. With Xcode.

[ "$(uname -s)" = Darwin ] ||
    fail "building the app needs a Mac with Xcode: check.sh --text makes the first part alone"

sdk=$(xcrun --sdk iphoneos --show-sdk-version 2> /dev/null) ||
    fail "Xcode has no iOS SDK"

[ "${sdk%%.*}" -ge 27 ] ||
    fail "Xcode's iOS SDK is $sdk, and the app is built with 27 or later"

build=${ZUTTO_IOS_BUILD:-"$repository/.build/ZuttoMobile"}
mkdir -p "$build"

# xcodebuild with what every build here has: the project, the folder to build in, and
# the packages at the revisions Xcode's Package.resolved has, as a release builds them.
# What it prints goes into a log, of which the errors and the end are shown when it fails.
xcode() {
    local log=$build/$1.log
    shift

    if ! xcodebuild "$@" \
        -project Zutto.xcodeproj \
        -derivedDataPath "$build" \
        -disableAutomaticPackageResolution \
        -skipPackagePluginValidation \
        > "$log" 2>&1; then
        grep -E '(error|failed):|recorded an issue' "$log" | sort -u | head -60 >&2 || true
        tail -30 "$log" >&2
        fail "xcodebuild failed: all of it is in $log"
    fi
}

# What a built app says of itself, compared with the project and the checkout.
check_built() {
    local built=$1 identifier=$2
    local said file

    [ -d "$built" ] ||
        fail "the build left no app at $built"

    said=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$built/Info.plist")
    [ "$said" = "$version" ] ||
        fail "$built says version '$said', and the project's is $version"

    said=$(/usr/libexec/PlistBuddy -c "Print CFBundleVersion" "$built/Info.plist")
    [ "$said" = "$build_number" ] ||
        fail "$built says build '$said', and the ZuttoMobile target's is $build_number"

    said=$(/usr/libexec/PlistBuddy -c "Print CFBundleIdentifier" "$built/Info.plist")
    [ "$said" = "$identifier" ] ||
        fail "$built is '$said', not $identifier"

    said=$(cat "$built/ZuttoCommit.txt" 2> /dev/null) ||
        fail "$built has no ZuttoCommit.txt, which the build phase \"Say the commit\" writes"
    [ "$said" = "$(expected_commit)" ] ||
        fail "$built says commit '$said', and this checkout is at '$(expected_commit)'"

    for file in check.sh commit.sh; do
        [ ! -e "$built/$file" ] ||
            fail "$built has $file in it: the ZuttoMobile folder's entry in project.xcproj excludes it from the target"
    done

    echo "check.sh: $(basename "$(dirname "$built")") is $identifier, $version ($build_number), from ${said:-no checkout}"
}

# 2. The SSH package on the Mac, with the versions its Package.resolved has. What its
# tests print is kept in a log, of which the failures and the end are shown.
check_ssh_on_the_mac() {
    local log=$build/ssh-mac.log
    local passed known

    echo "== $ssh and its tests on this Mac, with its own sshd"

    if ! ZUTTO_WARNINGS_FAIL=1 xcrun swift test \
        --only-use-versions-from-resolved-file \
        --package-path "$ssh" \
        --scratch-path "$build/$ssh" \
        > "$log" 2>&1; then
        grep -E 'error: |recorded an issue|✘' "$log" | sort -u | head -60 >&2 || true
        tail -20 "$log" >&2
        fail "$ssh does not build without a warning, or its tests fail: all of it is in $log"
    fi

    passed=$(sed -n 's/.*Test run with \([0-9][0-9]*\) tests\{0,1\} in .* passed.*/\1/p' "$log" | tail -1)
    known=$(sed -n 's/.*Test run with .* passed.* with \([0-9][0-9]*\) known issues\{0,1\}.*/\1/p' "$log" | tail -1)

    [ "${passed:-0}" -gt 0 ] ||
        fail "$ssh's test run passed without a test: $log"

    grep -q 'Suite SystemSSHDTests passed' "$log" ||
        fail "$ssh's tests against the Mac's sshd did not run: $log"

    echo "check.sh: $passed tests of $ssh passed on this Mac, with ${known:-0} known issues"

    # A Mac without a Secure Enclave, a virtual one, leaves those tests out: said, as
    # such a run did not show that a key of the Secure Enclave logs in.
    grep -q 'Suite SecureEnclaveTests passed' "$log" ||
        echo "check.sh:   NOT run: the tests with a key of the Secure Enclave, which this Mac does not have"

    if [ "${known:-0}" -gt 0 ]; then
        { grep -E 'recorded a known issue' "$log" || true; } | sed 's/^[^T]*Test /check.sh:   known: /' | cut -c1-220 | sort -u
    fi
}

check_ssh_on_the_mac

# The Simulator to test in, as a destination: the one that was said, else the first
# iPhone of the newest iOS, from 27 up, that is shut down. One that is started may have
# somebody's build in it, which a test run would end and install over, so it is taken
# only when it was said: "started" when there are only such, nothing when there is none.
simulator() {
    case ${ZUTTO_IOS_SIMULATOR:-} in
    '') ;;
    [0-9A-F][0-9A-F][0-9A-F][0-9A-F][0-9A-F][0-9A-F][0-9A-F][0-9A-F]-*-*-*-*)
        echo "platform=iOS Simulator,id=$ZUTTO_IOS_SIMULATOR"
        return
        ;;
    *)
        echo "platform=iOS Simulator,name=$ZUTTO_IOS_SIMULATOR"
        return
        ;;
    esac

    xcrun simctl list devices available |
        awk '
            /^-- / { version = ($2 == "iOS") ? $3 + 0 : 0 }
            version >= 27 && /^ +iPhone/ && match($0, /\([0-9A-F-]+\) \(/) {
                if ($0 !~ /\(Shutdown\)/) {
                    started = 1
                } else if (version > newest) {
                    newest = version
                    id = substr($0, RSTART + 1, RLENGTH - 4)
                }
            }
            END {
                if (id != "") print "platform=iOS Simulator,id=" id
                else if (started) print "started"
            }
        '
}

destination=$(simulator) || destination=

if [ "$destination" = started ]; then
    fail "every iPhone Simulator of iOS 27 or later here is started, perhaps with somebody's build in it: say which one to use with ZUTTO_IOS_SIMULATOR, by its name or its id (xcrun simctl list devices available)"
elif [ -n "$destination" ]; then
    echo "== The app and its tests, Debug, in the Simulator ($destination)"

    xcode simulator test -scheme ZuttoMobile -destination "$destination" -parallel-testing-enabled NO

    # Two bundles ran, the app's tests and the SSH package's, each with a line of its
    # own, and neither ran no test: a bundle whose tests were all left out passes too.
    runs=$(sed -n 's/.*Test run with \([0-9][0-9]*\) tests\{0,1\} in .* passed.*/\1/p' "$build/simulator.log")
    passed=$(printf '%s\n' "$runs" | awk '{ sum += $1 } END { print sum + 0 }')

    [ "$(printf '%s\n' "$runs" | grep -c .)" -ge 2 ] && ! printf '%s\n' "$runs" | grep -qx 0 ||
        fail "the app's tests and $ssh's did not both run a test and pass: $build/simulator.log"

    # And every suite of the SSH package that is not the Mac's alone passed there, by
    # its name: the suites are the test files, each named after its own.
    for suite in "$ssh"/Tests/"$ssh"Tests/*Tests.swift; do
        ! grep -q '^#if os(macOS)' "$suite" || continue

        suite=$(basename "$suite" .swift)

        grep -q "Suite $suite passed" "$build/simulator.log" ||
            fail "$ssh's suite $suite did not run and pass in the Simulator: $build/simulator.log"

        ssh_suites="${ssh_suites:+$ssh_suites, }$suite"
    done

    [ -n "${ssh_suites:-}" ] ||
        fail "$ssh has no suite that runs in the Simulator"

    echo "check.sh: $passed tests passed in the Simulator, the app's and $ssh's ($(printf '%s' "$runs" | tr '\n' '+')): $ssh_suites"

    check_built "$build/Build/Products/Debug-iphonesimulator/ZuttoMobile.app" "$debug_identifier"
elif [ $simulator_if_any = yes ]; then
    # Said where nobody can take the run for one that tested: in the output, and on
    # GitHub as a warning on the run itself.
    left_out="Xcode has no iPhone Simulator of iOS 27 or later here, so the app's tests, and $ssh's in a Simulator, were NOT run (--simulator-if-any)"

    echo "check.sh: WARNING: $left_out" >&2

    if [ -n "${GITHUB_ACTIONS:-}" ]; then
        echo "::warning title=The tests in a Simulator were not run::$left_out"
    fi
else
    fail "Xcode has no iPhone Simulator of iOS 27 or later to run the app's tests in (xcrun simctl list devices available)"
fi

echo "== The app for an iPhone, Release, unsigned"

xcode iphone build -scheme "ZuttoMobile (Release)" -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO

check_built "$build/Build/Products/Release-iphoneos/ZuttoMobile.app" "$release_identifier"

echo "check.sh: the app is as it has to be"
