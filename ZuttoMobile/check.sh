#!/bin/bash
#
# Checks Zutto's app for iOS, for a person and for GitHub alike (ios.yml).
#
#   ZuttoMobile/check.sh [--text] [--simulator-if-any]
#
# It has four parts, and stops at the first thing that is wrong:
#
#   1. Without Xcode, on a Mac or on Linux: the rules of the app's SSH package,
#      ZuttoSSH, of its engine, ZuttoEngine, of the extension that opens a message to
#      the phone, ZuttoNotifications, and of the engine's test app, ZuttoEngineDemo,
#      that no build holds, looked for as text in their files; what
#      build.sh reads of the project's file and compares with the package (build.sh
#      --check-project); what the project says of the app's own target and of the test
#      app's; and that the project's Package.resolved names every package of ZuttoSSH
#      and of ZuttoEngine at the revision the package's own names. It then says what
#      the app is built as: the version, the app's build number, and the catalog
#      versions and the least Linux agent it is compiled with, which decide whether it
#      works with the Zutto on a machine.
#
#      Of the app's own folders, ZuttoMobile and its tests', this is held: of Zutto's
#      code the app and its tests import ZuttoEngine and ZuttoTerminal alone, and the app
#      links nothing else of it; it names neither ZuttoRelay nor ZuttoAgent; it prints
#      nothing, keeps nothing in the user defaults, and touches neither the keychain nor
#      the network, and files in one place alone; every package that is built into it has
#      its license in it; its privacy manifest is there and says that a device's id is
#      collected and nothing else, and the extension uses nothing that needs one; it takes the
#      argument -preview, which starts it on made-up data, and only in a Debug build;
#      its entry file makes a made-up store nowhere but there;
#      the scheme's test action passes that argument, so that the tests the app hosts
#      never run on the real store; and the target's identifiers, version, build
#      number, its answer on encryption and schemes are as the project's rules say.
#
#      Of the extension: it links and imports ZuttoPush alone, reads the machines' keys and
#      never writes them, writes one other keychain item and one file, reaches no network, waits for nothing and logs nothing. And this
#      phone's key for the machines stays out of its reach: the app's own access group is
#      the first of its entitlements, where the key lies, and the extension is in the
#      shared one alone. The parts with Xcode read the same from the built app.
#   2. Builds ZuttoSSH for the Mac, a warning in it being an error, and runs all of its
#      tests there: those against a server inside the test, and those against the
#      Mac's own /usr/sbin/sshd, which each test starts as the current user on a free
#      port of 127.0.0.1 with a configuration, host key and authorized_keys of its own
#      in a temporary folder, and ends. Only a Mac can run the latter. One of them
#      halts its own process for a moment, as the system halts an app that was left,
#      and runs behind the others in a process of its own, so that no other test
#      stands still with it. Then the same
#      for ZuttoEngine: its tests on fakes, and those that log in and keep a machine's
#      connection for real, to an sshd of their own started the same way
#      (ZuttoEngine/Tools/test-sshd.sh); those that follow Zutto's own agent run when
#      ZUTTO_ENGINE_AGENT names a zutto-session built for this Mac, as Xcode's target
#      of that name is, and it says so when they were left out; and it builds the
#      engine once more in the Swift 6 language mode.
#   3. Builds the app, Debug, and runs its tests, ZuttoSSH's and ZuttoEngine's in a
#      Simulator, where the packages' tests against a server inside the test or on
#      fakes run and those against sshd do not, as the Simulator starts no program;
#      the app's own say that it was started on made-up data (ZuttoMobileAppTests), and
#      its UI tests over a real connection are left out (ZuttoEngine/Tools/test-app.sh
#      runs them). Its walks through the screens turned and with the largest text, which
#      the scheme's test action leaves out as they are slow, are run here;
#      then reads from the built app that it says the project's version, its own build
#      number, the Debug identifier and this checkout's commit. Then the engine's test
#      app with the tests it hosts, which are there for what only an app has, the
#      keychain. Its UI tests are built and not run: they drive the app against an
#      sshd somebody started for them.
#   4. Compiles the app for an iPhone, Release and unsigned, and reads the same from it,
#      that no cryptography but the system's is in it, which its answer on encryption
#      rests on, and that the licenses in it are the packages' own and none is missing;
#      and compiles the engine's test app for an iPhone.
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
# All four parts took about 55 minutes in a virtual Mac that had nothing else to do, most of it the
# third, with an empty folder to build in, which grew to about 6 GB.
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
ui_tests=ZuttoMobileUITests

# The app's extension, which opens a message to the phone while the app is not running.
notifications=ZuttoNotifications

# The app's SSH package, the only place that knows an SSH library.
ssh=ZuttoSSH

# The app's engine: everything below the screens. And its very plain test app, with
# the tests that drive it.
engine=ZuttoEngine
demo=ZuttoEngineDemo
demo_tests=ZuttoEngineDemoTests
demo_ui_tests=ZuttoEngineDemoUITests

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

# The lines of the app's files with a word in them, outside of what only a Debug build
# compiles (#if DEBUG, up to its #else or #endif) and of comments, each with its file
# and its number, or nothing.
#
#   outside_debug <word> <files, one a line>
outside_debug() {
    local word=$1 file

    while IFS= read -r file; do
        [ -n "$file" ] || continue

        awk -v name="$file" -v word="$word" '
            /^[[:space:]]*#if([[:space:]]|$)/ {
                depth++
                debug[depth] = ($0 ~ /^[[:space:]]*#if[[:space:]]+DEBUG[[:space:]]*$/)
                next
            }
            /^[[:space:]]*#(else|elseif)([[:space:]]|$)/ { debug[depth] = 0; next }
            /^[[:space:]]*#endif/ { if (depth > 0) depth--; next }
            /^[[:space:]]*\/\// { next }
            index($0, word) {
                inside = 0

                for (i = 1; i <= depth; i++) if (debug[i]) inside = 1

                if (!inside) print name ":" FNR ":" $0
            }
        ' "$file"
    done <<< "$2"
}

# The rules of the app's own folders that no build holds: the app's borders, what is the
# engine's to do and no screen's, and how the app is started for its tests.
check_text() {
    local found entry

    [ -d "$app" ] && [ -d "$tests" ] && [ -d "$ui_tests" ] ||
        fail "$app, $tests and $ui_tests are not all in $repository"

    # A screen reads the engine's objects and calls its functions: of Zutto's code the
    # app and its tests import the engine's two libraries and nothing below them, so
    # that no screen meets SSH, a protocol or the terminal library, as the engine's
    # test app does not.
    found=$(found_in "$(import_of 'Zutto(Client|Protocol|Push|SSH|Relay|Agent)|SwiftTerm|NIO[A-Za-z0-9_]*')" "$app" "$tests")
    refuse "the app imports $engine and ZuttoTerminal alone of Zutto's code" "$found"

    # The session side and the agent's program do not build for iOS.
    found=$(found_in 'ZuttoRelay|ZuttoAgent' "$app" "$tests")
    refuse "the app names neither ZuttoRelay nor ZuttoAgent" "$found"

    # What is printed ends in the system's log, where a screen's texts have no place.
    found=$(found_in '(^|[^A-Za-z0-9_])(print|debugPrint|dump|NSLog|os_log|Logger)\(' "$app")
    refuse "the app writes no log and prints nothing" "$found"

    # What the app keeps is the engine's to keep, which locks it with the phone and says when
    # it cannot be read. SwiftUI keeps which screen is open (@SceneStorage).
    found=$(found_in 'UserDefaults|@AppStorage' "$app")
    refuse "the app keeps nothing in the user defaults: a new use needs a reason in PrivacyInfo.xcprivacy, too" "$found"

    # The other interfaces Apple wants a reason for that have none there. Times of files and the
    # time since the start have theirs.
    found=$(found_in 'volume(Available|Total)Capacity|systemFreeSize|systemSize|statv?fs|getattrlist|activeInputModes' "$app" "$engine/Sources" "$ssh/Sources")
    refuse "the app asks neither for the disk's space nor for the active keyboards: a use needs a reason in PrivacyInfo.xcprivacy" "$found"

    found=$(found_in 'SecItem|SecureEnclave|import +(Security|CryptoKit|Network|WebKit)|URLSession|WKWebView' "$app")
    refuse "the keychain and the network are $engine's, and no screen's" "$found"

    # Only an app's delegate is told of Apple's token and of what arrives while the app is in
    # front, and hands both to the engine.
    found=$(found_in 'import +UserNotifications|UNUserNotificationCenter\.|(un)?registerForRemoteNotifications' "$app" | grep -v "^$app/App/AppDelegate.swift:" || true)
    refuse "notifications are $engine's, and only App/AppDelegate.swift hears of them from the system" "$found"

    found=$(found_in 'requestAuthorization|setBadgeCount|applicationIconBadgeNumber|removeAllDelivered|(un)?registerForRemoteNotifications\(' "$app")
    refuse "$engine asks the person for notifications, and has the number on the icon" "$found"

    # A picture or a file that is attached is copied and made smaller before the engine keeps it.
    found=$(found_in 'FileManager|FileHandle|\.write\(to:' "$app" | grep -v "^$app/Message/AttachmentMaker.swift:" || true)
    refuse "files are $engine's to keep; only Message/AttachmentMaker.swift makes copies of what is attached" "$found"

    # A UI test taps what it finds. It starts the app in one place, which passes
    # -preview, so that it never meets the machines of the person whose phone it is on.
    found=$(found_in 'XCUIApplication\(|launchArguments|import +Zutto' "$ui_tests" | grep -vE "^$ui_tests/Support/XCUIApplication\+(MadeUp|Live).swift:" || true)
    refuse "a UI test starts the app through XCUIApplication.launched(on:) alone, and imports nothing of Zutto's" "$found"

    # The tests that connect for real start it without -preview, and only with a machine of
    # their own in hand, which there is in a Simulator of their own alone.
    [ -n "$(found_in 'func launched\(on machine: TestMachine\)' "$ui_tests/Support/XCUIApplication+Live.swift")" ] &&
        [ "$(found_in 'XCUIApplication\(' "$ui_tests/Support/XCUIApplication+Live.swift" | grep -c .)" = 1 ] &&
        [ -n "$(found_in 'environment\["SIMULATOR_UDID"\] == device' "$ui_tests/Support/TestMachine.swift")" ] ||
        fail "$ui_tests starts the app on its real store in more than one place, or without asking for the Simulator that $engine/Tools/test-app.sh made: a UI test would tap in the person's own workspaces"

    [ -n "$(found_in 'launchArguments = \["-preview"' "$ui_tests")" ] ||
        fail "$ui_tests/Support/XCUIApplication+MadeUp.swift does not start the app with -preview: a UI test would tap in the person's own workspaces"

    # Started with -preview, the app takes the made-up store in place of the real
    # one: the tests it hosts start it so, and never read a keychain or connect to a
    # machine. Only a Debug build takes the argument: a Release build has no preview's
    # data, and what a person installs is always the real thing.
    found=$(found_in '"-preview"' "$app")

    [ -n "$found" ] ||
        fail "no file of $app takes the argument -preview: the tests the app hosts start it with it, and would run on the real store without"

    found=$(outside_debug '"-preview"' "$(find "$app" -name '*.swift' | LC_ALL=C sort)")
    refuse "the app takes the argument -preview only in a Debug build (#if DEBUG)" "$found"

    # The entry file chooses the app's store. A Release build has preview() too, and
    # gets a store of nothing from it, which passes for the real one: it takes a
    # machine, never connects to it, and forgets it when the app ends.
    entry=$(found_in '^[[:space:]]*@main([^A-Za-z0-9_]|$)' "$app" | sed 's/:.*//' | sort -u)

    [ -n "$entry" ] ||
        fail "no file of $app has the app's entry (@main on a line of its own)"

    # When a phone is told can be changed by whoever tries the rules out, in a Debug build. A
    # person's own app goes by the usual ones.
    found=$(outside_debug 'RulesAndLogPage(' "$(find "$app" -name '*.swift' | LC_ALL=C sort)")
    refuse "the page about the rules for notifications is in a Debug build alone (#if DEBUG)" "$found"
    found=$(grep -L -E '^#if DEBUG$' "$app"/Notifications/Rules/*.swift || true)
    refuse "every file of that page is inside #if DEBUG" "$found"

    found=$(outside_debug '.preview(' "$entry")
    refuse "the app's entry file makes a made-up store only in a Debug build (#if DEBUG); a #Preview goes into its screen's own file" "$found"

    # The demo is begun by the person, in one place, beside the app's own store.
    found=$(found_in '(ZuttoStore|:|=|return) *\.?demo\(\)' "$app" | grep -v "^$app/Demo/ShownStore.swift:" || true)
    refuse "the store of the demo is made in Demo/ShownStore.swift alone" "$found"

    [ "$(found_in 'ZuttoStore\.demo\(\)' "$app/Demo/ShownStore.swift" | grep -c .)" = 1 ] ||
        fail "$app/Demo/ShownStore.swift does not make the store of the demo in one place"
}

# The rules of the extension that no build holds. It has the keys that open the machines'
# messages and runs while the phone is locked, so it is as small as it can be: it opens one
# message, at once, and reaches nothing else.
check_notifications_text() {
    local found

    [ -d "$notifications" ] ||
        fail "$notifications is not in $repository"

    found=$(found_in '^[[:space:]]*(@[A-Za-z_]+(\([^)]*\))?[[:space:]]+)*((public|package|internal|fileprivate|private)[[:space:]]+)?import[[:space:]]' "$notifications")
    found=$(printf '%s\n' "$found" | grep -vE ':[[:space:]]*import (Foundation|UserNotifications|ZuttoPush)[[:space:]]*$' |
        grep -vE "^$notifications/SharedItem\.swift:[0-9]+:import Security[[:space:]]*\$" || true)
    refuse "$notifications imports ZuttoPush alone of Zutto's code, and Security in SharedItem.swift alone" "$found"

    # The keychain is in one file, and the keys that open the messages are the app's to write.
    found=$(found_in 'SecItem|kSec' "$notifications" | grep -v "^$notifications/SharedItem.swift:" || true)
    refuse "the keychain is read and written in $notifications/SharedItem.swift alone" "$found"

    found=$(found_in 'SecItemDelete' "$notifications")
    refuse "$notifications deletes nothing from the keychain" "$found"

    found=$(found_in '\.write\(' "$notifications/SharedKeys.swift")
    refuse "$notifications reads the machines' keys and never writes them" "$found"

    # Without a group it would look for an item among everything it reaches, and have one
    # land where the system puts it.
    found=$(found_in '^[[:space:]]*kSecAttrAccessGroup: group,$' "$notifications/SharedItem.swift")

    [ -n "$found" ] ||
        fail "$notifications/SharedItem.swift does not name the access group it reads from"

    # It has no privacy manifest, as it needs none: Apple wants a reason for each of these.
    found=$(found_in 'UserDefaults|@AppStorage|(creation|modification|contentModification)Date|attributesOfItem|systemUptime|mach_absolute_time|volume(Available|Total)Capacity|systemFreeSize|systemSize|statv?fs|getattrlist|activeInputModes' "$notifications" ZuttoRelay/Sources/ZuttoPush)
    refuse "$notifications uses no interface that Apple wants a reason for: a use needs a privacy manifest of its own" "$found"

    found=$(found_in 'FileManager|FileHandle|\.write\(to:|contentsOf:' "$notifications" | grep -v "^$notifications/SeenFile.swift:" || true)
    refuse "files are read and written in $notifications/SeenFile.swift alone" "$found"

    found=$(found_in 'URLSession|URLRequest|CFSocket|CFStream|NWConnection|UserDefaults' "$notifications")
    refuse "$notifications reaches no network, and keeps nothing in the user defaults" "$found"

    # What reads a file reads an address on the web as well, once there is one.
    found=$(found_in 'URL\((string|resource|dataRepresentation|from)|URLComponents|https?:' "$notifications")
    refuse "$notifications makes no address: what it reads and writes is a file in its own folder" "$found"

    # It hands the notification over in the same turn, whatever happens.
    found=$(found_in '(^|[^A-Za-z0-9_])(await|async|Task|DispatchQueue|DispatchSemaphore|Thread|Timer|sleep|usleep|fatalError|preconditionFailure|try!)([^A-Za-z0-9_]|$)' "$notifications" | grep -vE ':[0-9]+:[[:space:]]*//' || true)
    refuse "$notifications waits for nothing and gives up at nothing" "$found"

    found=$(found_in '(^|[^A-Za-z0-9_])(print|debugPrint|dump|NSLog|os_log|Logger)\(' "$notifications")
    refuse "$notifications writes no log and prints nothing: it knows what a message says" "$found"
}

# What is built into the app that others made, besides the packages, and the packages the
# project resolves that are not built into it, each with a name its symbols have: SwiftTerm
# takes some for Linux and Windows alone, and swift-crypto and swift-nio take the others for
# what the app does not use. The part with Xcode looks whether that is so.
licenses=$app/About/Licenses
other_licenses='Claude logo'
absent='h swift-argument-parser:ArgumentParser swift-asn1:SwiftASN1 swift-png:3PNG swift-system:SystemPackage'

# Where a package's license is, by its identity, whatever case its name has; nothing without one.
license_of() {
    find "$licenses" -iname "license-$1.txt"
}

# Whoever is handed the app is owed the licenses of what is in it.
check_licenses() {
    local package file name

    for package in $(pins "$engine/Package.resolved" | awk '{ print $1 }'); do
        file=$(license_of "$package")

        case " $absent " in
        *" $package "* | *" $package:"*)
            [ -z "$file" ] ||
                fail "$file is the license of a package that check.sh takes for not built into the app (absent)"
            ;;
        *)
            [ -n "$file" ] && [ -s "$file" ] ||
                fail "the package $package has no license in the app: $licenses/license-$package.txt has its LICENSE and behind it its NOTICE, if it has one"
            ;;
        esac
    done

    while IFS= read -r file; do
        name=$(basename "$file" .txt)
        name=${name#license-}

        [ "$name" = "$other_licenses" ] ||
            pins "$engine/Package.resolved" | awk '{ print $1 }' | grep -qix -- "$name" ||
            fail "$file is the license of nothing the app is built with"
    done < <(find "$licenses" -type f)

    [ -s "$app/PrivacyInfo.xcprivacy" ] ||
        fail "$app has no PrivacyInfo.xcprivacy: App Store Connect refuses an app that uses certain interfaces and does not say why"

    # What is collected is what the push server keeps, and is told to Apple and to the person
    # in the same words: a device's id, for the app to work, of nobody by name.
    [ "$(collected_data "$app/PrivacyInfo.xcprivacy")" = "NSPrivacyCollectedDataTypeDeviceID linked=false tracking=false NSPrivacyCollectedDataTypePurposeAppFunctionality" ] ||
        fail "$app/PrivacyInfo.xcprivacy says that something else is collected than a device's id, not linked, without tracking, for the app to work. The privacy policy and the answers in App Store Connect have to say the same. It says:
$(collected_data "$app/PrivacyInfo.xcprivacy")"

    [ "$(grep -A1 '<key>NSPrivacyTracking</key>' "$app/PrivacyInfo.xcprivacy" | tail -1 | tr -d '[:space:]')" = '<false/>' ] ||
        fail "$app/PrivacyInfo.xcprivacy says that the app tracks people"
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

# An import of one of these modules, whatever it says before the word and whether it
# takes the module whole or one declaration of it.
import_of() {
    echo '^[[:space:]]*(@[A-Za-z_]+(\([^)]*\))?[[:space:]]+)*((public|package|internal|fileprivate|private)[[:space:]]+)?import[[:space:]]+((struct|class|enum|protocol|typealias|func|let|var)[[:space:]]+)?('"$1"')([^A-Za-z0-9_]|$)'
}

# The rules of the engine that no build holds, and of the test app that uses it as an
# app does.
check_engine_text() {
    local found files sentence catalog=$engine/Sources/$engine/Resources/Localizable.xcstrings

    [ -d "$engine/Sources/$engine" ] && [ -d "$engine/Sources/ZuttoTerminal" ] && [ -d "$engine/Tests" ] ||
        fail "$engine is not in $repository with its two libraries and its tests"

    [ -d "$demo" ] && [ -d "$demo_tests" ] && [ -d "$demo_ui_tests" ] ||
        fail "$demo, $demo_tests and $demo_ui_tests are not all in $repository"

    # The engine has nothing of a screen, so that its tests run on a Mac in seconds,
    # and speaks SSH through the SSH package alone.
    found=$(found_in "$(import_of 'SwiftUI|UIKit|AppKit|NIO[A-Za-z0-9_]*')" "$engine/Sources/$engine")
    refuse "$engine imports neither SwiftUI, UIKit, AppKit nor a module of NIO" "$found"

    # No type of the shared libraries, of the SSH package or of the terminal library
    # is in the interface: an import that says nothing is internal
    # (InternalImportsByDefault), so the compiler refuses a public declaration that
    # names one, and no file hands one of those modules on.
    grep -q 'enableUpcomingFeature("InternalImportsByDefault")' "$engine/Package.swift" ||
        fail "$engine/Package.swift no longer enables InternalImportsByDefault, which keeps the shared libraries' types out of the engine's interface"

    found=$(found_in '^[[:space:]]*(@[A-Za-z_]+(\([^)]*\))?[[:space:]]+)*(public|package)[[:space:]]+import[[:space:]]+((struct|class|enum|protocol|typealias|func|let|var)[[:space:]]+)?(Zutto(Client|Protocol|Push|SSH|Relay|Agent)|SwiftTerm|NIO)' "$engine/Sources")

    # But for one file, and only within the package: the session of an attach, which
    # the engine hands its other library, is the shared library's session side, and
    # that library's shell takes it as such. No app sees a `package` declaration.
    found=$(printf '%s\n' "$found" | grep -vE "^$engine/Sources/$engine/Tab/TabSession\.swift:[0-9]+:package import Zutto(Client|Protocol)[[:space:]]*\$" || true)
    refuse "$engine hands on no module of the shared libraries, of $ssh or of the terminal library (public import), and within the package only the shared libraries, in Tab/TabSession.swift (package import)" "$found"

    found=$(found_in '@_exported|@_implementationOnly|@testable' "$engine/Sources")
    refuse "$engine imports plainly: no @_exported, @_implementationOnly or @testable" "$found"

    # What the engine has for its test app alone is marked for it (@_spi), in one
    # folder, and nothing else is marked so. Only the test app's folders import it: no
    # app, and no file of the engine's own or of its tests, which reach it as they
    # reach everything else.
    found=$(found_in '@_spi' "$engine/Sources")
    found=$(printf '%s\n' "$found" | grep -vE "^$engine/Sources/$engine/TestApp/[^:]*:[0-9]+:@_spi\\(ZuttoEngineDemo\\)[[:space:]]*\$" || true)
    refuse "$engine marks for one importer only what is its test app's, in its TestApp folder and on a line of its own: @_spi(ZuttoEngineDemo)" "$found"

    # The mark is on a declaration: on the line above an import it would mark the
    # import, which the engine's own files never do.
    found=$({ grep -rn -A1 --include='*.swift' '@_spi' "$engine/Sources" || true; } |
        { grep -E -- '-[0-9]+-[[:space:]]*(@[A-Za-z_]+(\([^)]*\))?[[:space:]]+)*((public|package|internal|fileprivate|private)[[:space:]]+)?import[[:space:]]' || true; })
    refuse "$engine imports nothing that is marked for one importer (@_spi above an import)" "$found"

    found=$(found_in '@_spi' "$app" "$tests" "$ssh" "$engine/Tests")
    refuse "only $demo imports what the engine has for its test app (@_spi)" "$found"

    found=$(found_in '@_spi' "$demo" "$demo_tests" "$demo_ui_tests")
    found=$(printf '%s\n' "$found" | grep -vE ':[[:space:]]*@_spi\(ZuttoEngineDemo\) import ZuttoEngine[[:space:]]*$' || true)
    refuse "$demo imports of what is marked for one importer only the engine's own for it: @_spi(ZuttoEngineDemo) import ZuttoEngine" "$found"

    found=$(found_in '^[[:space:]]*import[[:space:]]' "$engine/Sources")
    refuse "every import of $engine says what it is, internal or public" "$found"

    found=$(found_in 'ZuttoRelay|ZuttoAgent' "$engine/Sources" "$engine/Tests")
    refuse "$engine names neither ZuttoRelay nor ZuttoAgent, which do not build for iOS" "$found"

    # Only the person takes a session from another Zutto, in one place.
    found=$(found_in 'takingBack:[[:space:]]*true' "$engine/Sources")
    files=$(printf '%s\n' "$found" | sed -n 's/^\([^:]*\):.*/\1/p' | sort -u)

    [ "$(printf '%s' "$files" | grep -c . || true)" -le 1 ] ||
        fail "takingBack: true is written in one file of $engine, and is in:
$files"

    # Leaving never ends a session.
    found=$(found_in '\.terminate\(' "$engine/Sources")
    refuse "nothing in $engine calls terminate on a session's client" "$found"

    # One place keeps things.
    found=$(found_in 'SecItem|SecureEnclave|SecKey|SecAccessControl' "$engine/Sources")
    found=$(printf '%s\n' "$found" | grep -v "^$engine/Sources/$engine/Kept/" || true)
    refuse "the keychain and the Secure Enclave are named in $engine's Kept alone" "$found"

    # One place speaks to anything but the person's machines: to the server that passes
    # their messages on, which is told nothing of a machine but an address made for it.
    found=$(found_in 'URLSession|URLRequest\(|(^|[^A-Za-z])NWConnection|CFStream|CFSocket' "$engine/Sources")
    found=$(printf '%s\n' "$found" | grep -v "^$engine/Sources/$engine/Push/PushServer.swift:" || true)
    refuse "the push server is asked in $engine's Push/PushServer.swift alone, and nothing else is reached but through $ssh" "$found"

    # One place speaks to the system about notifications: a store that is made up, or a
    # test's, never does.
    found=$(found_in 'UserNotifications|UNUserNotification|UNNotification' "$engine/Sources" | grep -v "^$engine/Sources/$engine/Push/SystemNotifications.swift:" || true)
    refuse "the system's notifications are in $engine's Push/SystemNotifications.swift alone" "$found"

    found=$(found_in 'UserDefaults|@AppStorage' "$engine/Sources")
    refuse "$engine keeps nothing in the user defaults" "$found"

    # The log is the system's.
    found=$(found_in '(^|[^A-Za-z0-9_])(print|debugPrint|NSLog)\(' "$engine/Sources")
    refuse "$engine prints nothing (Logger)" "$found"

    # The engine is one code for the iPhone, the Simulator and the Mac its tests run
    # on, but for two things. The Simulator's software key, in place of the Secure
    # Enclave's, is compiled for the Simulator alone, so that an iPhone never falls
    # back to it. And the phone's own services are made for iOS alone, in one file: on
    # a Mac the folder they keep their files in is the Mac app's own. The other library
    # is for iOS alone, each file as a whole.
    found=$(found_in '^[[:space:]]*#(if|elseif)' "$engine/Sources/$engine")
    found=$(printf '%s\n' "$found" |
        grep -vE "^$engine/Sources/$engine/Kept/[^:]*:[0-9]+:[[:space:]]*#if targetEnvironment\(simulator\)[[:space:]]*\$" |
        grep -vE "^$engine/Sources/$engine/State/ZuttoStore\+Live\.swift:[0-9]+:#if os\(iOS\)[[:space:]]*\$" |
        grep -vE "^$engine/Sources/$engine/Preview/[^:]*:[0-9]+:[[:space:]]*#if !?DEBUG[[:space:]]*\$" || true)
    refuse "$engine has no #if but targetEnvironment(simulator) in its Kept, os(iOS) around the phone's own services in State/ZuttoStore+Live.swift, and DEBUG in its Preview, whose scenes only a Debug build has" "$found"

    # The README's code is compiled: each sample is word for word in a file of the
    # test app, between the line that names it and the next such line.
    local readme=$engine/README.md samples=$demo/ReadmeSamples.swift name

    for name in $(sed -n 's/^<!-- sample: \(.*\) -->$/\1/p' "$readme"); do
        diff \
            <(awk -v name="$name" '$0 == "<!-- sample: " name " -->" { found = 1; next } found && /^```swift$/ { on = 1; next } on && /^```$/ { exit } on' "$readme") \
            <(awk -v name="$name" '/^\/\/ sample: / { on = ($0 == "// sample: " name); next } on' "$samples" | sed -e :a -e '/^\n*$/{$d;N;ba' -e '}') \
            > /dev/null ||
            fail "the sample \"$name\" of $readme is not what $samples compiles"
    done

    [ "$(grep -c '^```swift$' "$readme")" = "$(grep -c '^<!-- sample: ' "$readme")" ] ||
        fail "every piece of code in $readme is a sample that $samples compiles"

    # The scenes of the previews are a Debug build's alone. What plays the machines is in a
    # Release build too, for the demo, and reaches nothing that is real there: neither the
    # phone's files, its keychain and keys, nor a network.
    found=$(grep -L -E '^#if DEBUG$' "$engine/Sources/$engine/Preview/Played/PreviewScene+Store.swift" || true)
    refuse "the scenes of $engine's previews are inside #if DEBUG" "$found"

    found=$(grep -L -E '^#if DEBUG$' "$engine/Sources/$engine/Preview/Played/PlayedScreen.swift" "$engine/Sources/$engine/Preview/Played/RecordedProgram.swift" || true)
    refuse "the recorded screens of $engine's previews, one of which looks like Claude Code's, are inside #if DEBUG" "$found"

    found=$(found_in 'SystemKeychain|DeviceKeys|SSHConnector\(|SystemNetworkWatch|SystemNotifications|URLSession|PushServer\(|(^|[^A-Za-z])NW[A-Z]' "$engine/Sources/$engine/Preview" | grep -vE 'Fake(SSHConnector|PushServer)\(\)' || true)
    refuse "$engine's Preview names nothing of the phone's own: what it plays reaches neither the keychain nor a network" "$found"

    found=$(outside_debug 'KeptFolder' "$(find "$engine/Sources/$engine/Preview" -name '*.swift' | LC_ALL=C sort)")
    refuse "$engine's Preview keeps nothing in a folder, but for a UI test of a Debug build (#if DEBUG)" "$found"

    # And nothing outside that file names the folder in Application Support.
    found=$(found_in 'applicationSupportDirectory|EngineServices\.live|\.live\(deviceName' "$engine/Sources/$engine")
    found=$(printf '%s\n' "$found" | grep -v "^$engine/Sources/$engine/State/ZuttoStore+Live.swift:" || true)
    refuse "the phone's own services are made in $engine's State/ZuttoStore+Live.swift alone" "$found"

    # A terminal view is made in one place, which asks whether the app is in front: a
    # view made while the app counts as in the background is handed to a terminal
    # that draws nothing.
    found=$(found_in '(^|[^A-Za-z0-9_])PhoneTerminalView\(' "$engine/Sources/ZuttoTerminal")

    [ "$(printf '%s' "$found" | grep -c . || true)" -eq 1 ] ||
        fail "a terminal view is made in one place of ZuttoTerminal, and PhoneTerminalView( is written in:
$found"

    found=$(found_in '^[[:space:]]*#(if|elseif)' "$engine/Sources/ZuttoTerminal")
    found=$(printf '%s\n' "$found" | grep -vE ':[[:space:]]*#if os\(iOS\)[[:space:]]*$' || true)
    refuse "ZuttoTerminal has no #if but os(iOS)" "$found"

    # A sentence of the engine's is in its string catalog, under itself as its key.
    # What a sentence has put into it stands in the key as the system writes it: a
    # count, which is a number, as %lld, and anything else, which is a text, as %@.
    [ -f "$catalog" ] ||
        fail "$engine has no string catalog at $catalog"

    while IFS= read -r sentence; do
        [ -n "$sentence" ] || continue

        grep -qF "    \"$sentence\" : " "$catalog" ||
            fail "$catalog lacks the engine's sentence: $sentence"
    done <<< "$({ grep -rhoE --include='*.swift' '\.engine\("([^"\\]|\\.)*"\)' "$engine/Sources/$engine" || true; } | sed 's/^\.engine("//; s/")$//; s/\\([A-Za-z_.]*[cC]ount)/%lld/g; s/\\([^)]*)/%@/g' | sort -u)"

    # The test app uses the engine as an app does: of Zutto's code it imports the
    # engine's two libraries, and nothing below them.
    found=$(found_in "$(import_of 'Zutto(Client|Protocol|Push|SSH|Relay|Agent)|SwiftTerm|NIO[A-Za-z0-9_]*')" "$demo" "$demo_tests" "$demo_ui_tests")
    refuse "$demo imports $engine and ZuttoTerminal alone of Zutto's code" "$found"

    found=$(found_in 'ZuttoRelay|ZuttoAgent' "$demo" "$demo_tests" "$demo_ui_tests")
    refuse "$demo names neither ZuttoRelay nor ZuttoAgent" "$found"

    # Only the tests the app hosts reach inside the engine, for what needs an app: the
    # keychain, and a window in which a view takes the keyboard. The app itself and the tests that drive it use what is public.
    found=$(found_in '@testable' "$demo" "$demo_ui_tests")
    refuse "$demo and $demo_ui_tests import plainly, as an app does" "$found"

    found=$(found_in '(^|[^A-Za-z0-9_])(print|debugPrint|NSLog)\(' "$demo")
    refuse "$demo prints nothing" "$found"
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

# The access groups a file of entitlements names, in its order, one a line.
access_groups() {
    awk '
        /<key>keychain-access-groups<\/key>/ { named = 1; next }
        named && /<\/array>/ { exit }
        named && match($0, /<string>.*<\/string>/) { print substr($0, RSTART + 8, RLENGTH - 17) }
    ' "$1"
}

# What a privacy manifest says is collected, a kind a line: its name, whether it is linked to
# the person, whether it is for tracking, and what for.
collected_data() {
    tr -d '\n\t' < "$1" |
        sed -e 's/.*<key>NSPrivacyCollectedDataTypes<\/key>//' -e 's/<key>NSPrivacyAccessedAPITypes<\/key>.*//' -e 's/<\/dict>/&\
/g' |
        sed -n 's/.*<key>NSPrivacyCollectedDataType<\/key><string>\([^<]*\)<\/string><key>NSPrivacyCollectedDataTypeLinked<\/key><\([a-z]*\)\/><key>NSPrivacyCollectedDataTypeTracking<\/key><\([a-z]*\)\/><key>NSPrivacyCollectedDataTypePurposes<\/key><array>\(.*\)<\/array><\/dict>.*/\1 linked=\2 tracking=\3 \4/p' |
        sed -e 's/<\/string><string>/ /g' -e 's/<[^>]*>//g'
}

# The keys of a file of entitlements, one a line.
entitled_to() {
    sed -n 's/.*<key>\(.*\)<\/key>.*/\1/p' "$1"
}

# This phone's key for logging in to the machines lies in the app's own access group: in the
# other it would be the extension's to read, which opens what strangers send. The engine names
# that group each time (SystemKeychain), and the app's own stands first all the same: whatever
# names none lands in the first. And the extension is in the shared group alone.
check_entitlements() {
    local own='$(AppIdentifierPrefix)$(PRODUCT_BUNDLE_IDENTIFIER)'
    local shared='$(AppIdentifierPrefix)$(ZUTTO_PUSH_GROUP)'
    local target file name found config group identifier

    for target in ZuttoMobile "$demo" "$notifications"; do
        file=$target/$target.entitlements

        # One that is for one configuration or system alone counts before the one that is for
        # all, which is the one that is read here. And nobody else looks at the entitlements
        # of a Release build, which is not signed here.
        for name in CODE_SIGN_ENTITLEMENTS INFOPLIST_FILE CURRENT_PROJECT_VERSION; do
            found=$(target_block "$target" | grep -F "\"$name[" || true)

            [ -z "$found" ] ||
                fail "the $target target sets $name for some builds alone, and has to have one for all:
$found"
        done

        [ "$(setting "$target" CODE_SIGN_ENTITLEMENTS)" = "$file" ] && [ -f "$file" ] ||
            fail "the $target target is not signed with $file"

        # What is commented out there would be read here.
        ! grep -q '<!--' "$file" "$target/Info.plist" ||
            fail "$file or $target/Info.plist has a comment, which this script does not tell from the rest"

        [ "$(setting "$target" INFOPLIST_FILE)" = "$target/Info.plist" ] && grep -qF "<string>$shared</string>" "$target/Info.plist" ||
            fail "$target/Info.plist does not say the access group that app and extension share (ZuttoPushGroup)"
    done

    # The extension does not even know the other one's name.
    ! grep -q ZuttoOwnGroup "$notifications/Info.plist" ||
        fail "$notifications/Info.plist says the app's own access group, which is none of the extension's business"

    for target in ZuttoMobile "$demo"; do
        [ "$(grep -A1 '<key>ZuttoOwnGroup</key>' "$target/Info.plist" | sed -n 's/.*<string>\(.*\)<\/string>.*/\1/p')" = "$own" ] ||
            fail "$target/Info.plist does not say the app's own access group (ZuttoOwnGroup): it would find none of its keys"

        [ "$(access_groups "$target/$target.entitlements")" = "$own
$shared" ] ||
            fail "$target/$target.entitlements names other access groups than the app's own first and then the shared one: this phone's key lies in the first, and may not lie where the extension reads. It names:
$(access_groups "$target/$target.entitlements")"
    done

    [ "$(access_groups "$notifications/$notifications.entitlements")" = "$shared" ] &&
        [ "$(entitled_to "$notifications/$notifications.entitlements")" = keychain-access-groups ] ||
        fail "$notifications/$notifications.entitlements entitles the extension to more than the access group it shares with the app"

    [ "$(entitled_to ZuttoMobile/ZuttoMobile.entitlements | tr '\n' ' ')" = 'aps-environment keychain-access-groups ' ] ||
        fail "ZuttoMobile/ZuttoMobile.entitlements entitles the app to something else than messages and its access groups"

    # Each build has a group of its own, as it has an identifier of its own: a Debug build
    # would take the registration of the person's app for one that nobody wants, and end it.
    for config in Debug Release; do
        identifier=$(setting ZuttoMobile "PRODUCT_BUNDLE_IDENTIFIER[config=$config]")
        group=$(setting ZuttoMobile "ZUTTO_PUSH_GROUP[config=$config]")

        [ "$group" = "$identifier.push" ] ||
            fail "the shared access group of the app's $config build is '$group', not $identifier.push"

        [ "$(setting "$notifications" "ZUTTO_PUSH_GROUP[config=$config]")" = "$group" ] ||
            fail "the $notifications target's shared access group in a $config build is not the app's, '$group': it would find no key"

        # The system runs an extension only under its app's identifier.
        [ "$(setting "$notifications" "PRODUCT_BUNDLE_IDENTIFIER[config=$config]")" = "$identifier.Notifications" ] ||
            fail "the $notifications target's $config identifier is not $identifier.Notifications"
    done

    [ "$(setting "$demo" ZUTTO_PUSH_GROUP)" = '$(PRODUCT_BUNDLE_IDENTIFIER).push' ] ||
        fail "the $demo target shares no access group of its own: it would end the registration of the app beside it"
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
    ZuttoMobile | ZuttoMobileTests | "$ui_tests" | "$notifications" | "$demo" | "$demo_tests" | "$demo_ui_tests") return 0 ;;
    *) return 1 ;;
    esac
}

# What is wrong with the folders of the project's tree, a line each, or nothing: a
# folder of the app for iOS that is a member of another target, and a file of another
# folder that is a member of a target of the app for iOS. Each entry of the tree is read
# whole, whether it is written on one line or on many.
foreign_members() {
    awk -v names="$(target_names | tr '\n' '|')" -v ios="ZuttoMobile|ZuttoMobileTests|$ui_tests|$notifications|$demo|$demo_tests|$demo_ui_tests" '
        function judge(entry,    path, count, list, i, other) {
            if (!match(entry, /"path": "[^"]*"/)) return

            path = substr(entry, RSTART + 9, RLENGTH - 10)
            count = split(names, list, "|")

            if (index("|" ios "|", "|" path "|")) {
                for (i = 1; i <= count; i++) {
                    other = list[i]

                    if (other != "" && other != path && index(entry, "\"" other "\""))
                        print "the folder " path " has files in the target " other
                }

                return
            }

            for (i = 1; i <= count; i++) {
                other = list[i]

                if (other != "" && index("|" ios "|", "|" other "|") && index(entry, "\"" other "\""))
                    print path " has files in " other ", a target of the app for iOS"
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
    local versions number name found scheme ids demo_ids id target other allowed product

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

    # An extension has its app's number, so that one build is one thing.
    [ "$(setting "$notifications" CURRENT_PROJECT_VERSION)" = "$number" ] ||
        fail "the $notifications target's CURRENT_PROJECT_VERSION is '$(setting "$notifications" CURRENT_PROJECT_VERSION)', and the app's is $number: the two rise together"

    [ -z "$(setting "$notifications" MARKETING_VERSION)" ] ||
        fail "the $notifications target has a MARKETING_VERSION of its own"

    check_entitlements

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

    # Rests on what the part with Xcode looks for: no cryptography but the system's.
    [ "$(setting ZuttoMobile INFOPLIST_KEY_ITSAppUsesNonExemptEncryption)" = NO ] ||
        fail "the ZuttoMobile target does not say ITSAppUsesNonExemptEncryption = NO: App Store Connect asks at each upload"

    # Two apps with one identifier must never be offered on one system: the app is for
    # the iPhone, and for no Mac and no Vision Pro that would run an iPhone's app.
    for name in SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD SUPPORTS_MACCATALYST SUPPORTS_XR_DESIGNED_FOR_IPHONE_IPAD; do
        [ "$(setting ZuttoMobile "$name")" = NO ] ||
            fail "$name of the ZuttoMobile target is '$(setting ZuttoMobile "$name")', not NO: the iOS app has the Mac app's identifiers, and is offered on the iPhone alone"

        [ "$(setting "$notifications" "$name")" = NO ] ||
            fail "$name of the $notifications target is not NO, as the app's is"
    done

    # Shared code comes from the two libraries that build for iOS: no product that does
    # not, no file of another folder, and no target of the Mac's.
    for name in ZuttoMobile ZuttoMobileTests; do
        found=$(target_block "$name" | grep -E '"product-name": "(ZuttoRelay|ZuttoAgent)' || true)

        [ -z "$found" ] ||
            fail "the $name target links what does not build for iOS:
$found"
    done

    # Nothing of the Mac's links the SSH package, which comes to the app with its engine.
    while IFS= read -r target; do
        is_ios "$target" || ! target_block "$target" | grep -q "\"product-name\": \"$ssh" ||
            fail "the $target target links $ssh, which is the app for iOS's alone"
    done <<< "$(target_names)"

    grep -qF "{ \"path\": \"$ssh\" }" "$project" ||
        fail "$ssh is not in the project's tree as { \"path\": \"$ssh\" }: only a package in the tree has its tests in a scheme"

    # The engine is in the tree as the SSH package is. The app and the test app link
    # its two libraries, and nothing of the Mac's links them. The test app links
    # nothing else, as it is there to use the engine as an app does. The app links
    # nothing else of Zutto's: what is below the engine comes with it, and a library
    # that is linked is one a screen can import. What else it links is its owner's.
    grep -qF "{ \"path\": \"$engine\" }" "$project" ||
        fail "$engine is not in the project's tree as { \"path\": \"$engine\" }: only a package in the tree has its tests in a scheme"

    for name in ZuttoMobile "$demo"; do
        for product in "$engine" ZuttoTerminal; do
            target_block "$name" | grep -q "\"product-name\": \"$product\"" ||
                fail "the $name target does not link $product"
        done
    done

    found=$(target_block "$demo" | sed -n 's/.*"product-name": "\(.*\)",$/\1/p' | grep -vxE "$engine|ZuttoTerminal" || true)

    [ -z "$found" ] ||
        fail "the $demo target links more than $engine and ZuttoTerminal:
$found"

    found=$(target_block ZuttoMobile | sed -n 's/.*"product-name": "\(.*\)",$/\1/p' | grep -xE "Zutto(Client|Protocol|Push)|$ssh|SwiftTerm" || true)

    [ -z "$found" ] ||
        fail "the ZuttoMobile target links what is below its engine, which it gets with $engine and ZuttoTerminal:
$found"

    found=$(target_block ZuttoMobileTests | sed -n 's/.*"product-name": "\(.*\)",$/\1/p' | grep -xE "Zutto(Client|Protocol|Push)|$ssh|$engine|ZuttoTerminal|SwiftTerm" || true)

    [ -z "$found" ] ||
        fail "the ZuttoMobileTests target links a library of Zutto's, which the tests get through the app that hosts them, and would have in their process twice:
$found"

    # The extension opens messages, and has nothing in it that it does not need for that:
    # no terminal, no connection, nothing of the engine's.
    found=$(target_block "$notifications" | sed -n 's/.*"product-name": "\(.*\)",$/\1/p')

    [ "$found" = ZuttoPush ] ||
        fail "the $notifications target links ZuttoPush and nothing else, and links:
$found"

    [ "$(dependencies_of ZuttoMobile)" = "$notifications" ] ||
        fail "the ZuttoMobile target does not depend on $notifications alone, which it brings"

    for name in "$ui_tests" "$demo_tests" "$demo_ui_tests"; do
        [ -z "$(target_block "$name" | grep '"product-name"' || true)" ] ||
            fail "the $name target links a library: the tests the test app hosts get the engine through it, and those that drive an app need none"
    done

    while IFS= read -r target; do
        is_ios "$target" || ! target_block "$target" | grep -qE "\"product-name\": \"($engine|ZuttoTerminal)\"" ||
            fail "the $target target links $engine or ZuttoTerminal, which are the app for iOS's alone"
    done <<< "$(target_names)"

    # The test app stands beside the app on a phone, and its two builds beside each
    # other, each under an identifier of its own: a Debug build's says `debug`, so
    # that it reaches the debug agents alone, as the tests need it, and a Release
    # build's does not, so that a person sees the Zutto they use with it. It is
    # offered on the iPhone alone, as the app is.
    demo_identifier=$(setting "$demo" 'PRODUCT_BUNDLE_IDENTIFIER[config=Debug]')
    demo_release_identifier=$(setting "$demo" 'PRODUCT_BUNDLE_IDENTIFIER[config=Release]')

    case .$demo_identifier. in
    *.debug.*) ;;
    *) fail "the Debug identifier of the $demo target, '$demo_identifier', has no part 'debug': the tests' app would reach the person's agents" ;;
    esac

    case .$demo_release_identifier. in
    .. | *.debug.*) fail "the Release identifier of the $demo target, '$demo_release_identifier', is missing or has a part 'debug': it would reach the debug agents, and not the person's" ;;
    esac

    [ "$demo_identifier" != "$demo_release_identifier" ] ||
        fail "the $demo target has one identifier, '$demo_identifier', for both builds: one would take the other's place on a phone"

    for id in "$demo_identifier" "$demo_release_identifier"; do
        [ "$id" != "$debug_identifier" ] && [ "$id" != "$release_identifier" ] ||
            fail "the $demo target has the app's identifier, '$id': it would take the app's place on a phone, with its key and its machines"
    done

    [ -z "$(setting "$demo" PRODUCT_BUNDLE_IDENTIFIER)" ] ||
        fail "the $demo target has an identifier for every configuration: it has one for each, a Debug build's with 'debug' in it"

    for name in SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD SUPPORTS_MACCATALYST SUPPORTS_XR_DESIGNED_FOR_IPHONE_IPAD; do
        [ "$(setting "$demo" "$name")" = NO ] ||
            fail "$name of the $demo target is '$(setting "$demo" "$name")', not NO"
    done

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

    # The app's schemes build the app and its tests alone, the test app's the test app
    # and its tests alone, and none gathers code coverage.
    ids=$(target_block ZuttoMobile | sed -n 's/^      "id": "\(.*\)",$/\1/p')
    ids="$ids $(target_block ZuttoMobileTests | sed -n 's/^      "id": "\(.*\)",$/\1/p')"
    ids="$ids $(target_block "$ui_tests" | sed -n 's/^      "id": "\(.*\)",$/\1/p')"
    demo_ids=$(target_block "$demo" | sed -n 's/^      "id": "\(.*\)",$/\1/p')
    demo_ids="$demo_ids $(target_block "$demo_tests" | sed -n 's/^      "id": "\(.*\)",$/\1/p')"
    demo_ids="$demo_ids $(target_block "$demo_ui_tests" | sed -n 's/^      "id": "\(.*\)",$/\1/p')"

    for scheme in "$schemes/ZuttoMobile.xcscheme" "$schemes/ZuttoMobile (Release).xcscheme" "$schemes/$demo.xcscheme" "$schemes/$demo (Release).xcscheme"; do
        [ -f "$scheme" ] ||
            fail "there is no scheme $(basename "$scheme")"

        # Every reference, wherever on its line it is written. The scheme with the
        # tests has the SSH package's and the engine's too, which each package's own
        # names stand for.
        allowed=$ids

        if [ "$scheme" = "$schemes/ZuttoMobile.xcscheme" ]; then
            allowed="$ids ${ssh}Tests ${engine}Tests ZuttoTerminalTests"

            for name in "${ssh}Tests" "${engine}Tests" ZuttoTerminalTests; do
                grep -qE "BlueprintIdentifier[[:space:]]*=[[:space:]]*\"$name\"" "$scheme" ||
                    fail "the scheme ZuttoMobile does not run $name, a package's tests"
            done
        elif [ "$scheme" = "$schemes/$demo.xcscheme" ] || [ "$scheme" = "$schemes/$demo (Release).xcscheme" ]; then
            allowed=$demo_ids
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

    # The tests the app hosts start the app, and start it on made-up data: the test
    # action passes -preview itself, and takes nothing from the launch action, whose
    # arguments are the owner's to change.
    found=$(sed -n '/<TestAction/,/<\/TestAction>/p' "$schemes/ZuttoMobile.xcscheme" | tr '\n' ' ')

    printf '%s' "$found" | grep -qE 'shouldUseLaunchSchemeArgsEnv[[:space:]]*=[[:space:]]*"NO"' ||
        fail "the test action of the scheme ZuttoMobile takes the launch action's arguments: it has its own (shouldUseLaunchSchemeArgsEnv = \"NO\")"

    printf '%s' "$found" | grep -qE '<CommandLineArgument[[:space:]]+argument[[:space:]]*=[[:space:]]*"-preview"[[:space:]]+isEnabled[[:space:]]*=[[:space:]]*"YES"' ||
        fail "the test action of the scheme ZuttoMobile does not pass -preview: the tests the app hosts would start it on the real store"

    # No scheme of the Mac's builds the SSH package or the engine.
    for scheme in "$schemes"/*.xcscheme; do
        case $(basename "$scheme") in
        ZuttoMobile* | "$demo.xcscheme" | "$demo (Release).xcscheme") ;;
        *)
            ! grep -qE "$ssh|$engine|ZuttoTerminal" "$scheme" ||
                fail "the scheme $(basename "$scheme") names $ssh or $engine, which only the schemes of the app for iOS build"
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

    # The engine names the two packages beside it, by their folders, and the terminal
    # library, whose view its other library has: at the tag ZuttoRelay takes it at,
    # as the two are one package in every build. What its tests are built with is
    # what those bring, at the revisions Xcode has.
    found=$(grep -nE '\.package\(' "$engine/Package.swift" |
        grep -vE '\.package\(path: "\.\./(ZuttoRelay|ZuttoSSH)"\)' |
        grep -vE '\.package\(url: "[^"]*/SwiftTerm", exact: "[^"]*"\)' || true)

    [ -z "$found" ] ||
        fail "$engine/Package.swift names a package beside ZuttoRelay and $ssh by their folders, and the terminal library at an exact tag:
$found"

    local relays engines

    relays=$(sed -n 's/.*\.package(url: "\([^"]*\/SwiftTerm\)", exact: "\([^"]*\)").*/\1 \2/p' ZuttoRelay/Package.swift)
    engines=$(sed -n 's/.*\.package(url: "\([^"]*\/SwiftTerm\)", exact: "\([^"]*\)").*/\1 \2/p' "$engine/Package.swift")

    [ -n "$engines" ] && [ "$engines" = "$relays" ] ||
        fail "$engine/Package.swift takes the terminal library at '$engines', and ZuttoRelay/Package.swift at '$relays': the engine takes it where ZuttoRelay does"

    [ -f "$engine/Package.resolved" ] ||
        fail "$engine/Package.resolved is missing: the package's pins are committed"

    missing=$(LC_ALL=C join -v 1 <(pins "$engine/Package.resolved") <(pins "$resolved") | awk '{ print $1 }' | tr '\n' ' ')

    [ -z "$missing" ] ||
        fail "Xcode's Package.resolved lacks what $engine's tests are built with: $missing"

    differing=$(LC_ALL=C join <(pins "$engine/Package.resolved") <(pins "$resolved") | awk '$2 != $3 { print $1 }' | tr '\n' ' ')

    [ -z "$differing" ] ||
        fail "Xcode's Package.resolved and $engine's name other revisions of: $differing"

    missing=$(LC_ALL=C join -v 1 <(pins "$ssh/Package.resolved") <(pins "$engine/Package.resolved") | awk '{ print $1 }' | tr '\n' ' ')

    [ -z "$missing" ] ||
        fail "$engine/Package.resolved lacks what $ssh brings: $missing"

    engine_pins=$(pins "$engine/Package.resolved" | wc -l | tr -d ' ')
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
    echo "check.sh: the $engine_pins packages $engine's tests are built with are in Xcode's Package.resolved at the same revisions"
    echo "check.sh: the engine's test app is $demo_identifier in a Debug build, which reaches the debug agents, and $demo_release_identifier in a Release build, which reaches the person's: each beside the app on a phone"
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

# No error, as TestFlight takes a build without it. App Review does not.
warn_of_the_policy() {
    if [ -n "$(found_in 'title: "Privacy Policy", address: ""' "$app")" ]; then
        echo "check.sh: WARNING: the app has no address of its privacy policy ($app/About/AboutLink.swift), which the App Store wants in it: do not submit it so" >&2
    fi
}

check_text
check_notifications_text
check_licenses
check_ssh_text
check_engine_text
check_project
say_what_it_is
warn_of_the_policy

if [ $text_only = yes ]; then
    echo "check.sh: the text and the project's file are as they have to be; nothing was built (--text)"
    exit 0
fi

# 2 to 4. With Xcode.

[ "$(uname -s)" = Darwin ] ||
    fail "building the app needs a Mac with Xcode: check.sh --text makes the first part alone"

# What is linked into the app for an iPhone, by the symbols of its program.
check_what_is_in_it() {
    local built=$1 symbols=$build/symbols.txt
    local entry package file checkout name

    nm -j "$built/ZuttoMobile" > "$symbols" 2> /dev/null && grep -q CryptoKit "$symbols" ||
        fail "the symbols of $built/ZuttoMobile cannot be read"

    # A stripped program names what it takes from the system alone, and would pass whatever is
    # built into it.
    grep -q NIOSSH "$symbols" ||
        fail "$built/ZuttoMobile does not name NIOSSH, which is built into it: it is stripped, and does not say what is in it"

    # swift-crypto hands on the system's own, and brings a library for other systems.
    ! grep -qiE 'boringssl|CCrypto' "$symbols" ||
        fail "$built has cryptography that is not the system's: its answer on encryption (ITSAppUsesNonExemptEncryption) rests on having none"

    # The same of the extension, which has nothing else of the app's in it either.
    nm -j "$built/PlugIns/$notifications.appex/$notifications" > "$symbols.appex" 2> /dev/null &&
        grep -q CryptoKit "$symbols.appex" && grep -q ZuttoPush "$symbols.appex" ||
        fail "the symbols of $built/PlugIns/$notifications.appex cannot be read"

    ! grep -qiE 'boringssl|CCrypto|NIOSSH|SwiftTerm|Zutto(Engine|Client|Protocol|SSH)' "$symbols.appex" ||
        fail "$notifications.appex has more in it than what opens a message: $(grep -oiE 'boringssl|CCrypto|NIOSSH|SwiftTerm|Zutto(Engine|Client|Protocol|SSH)' "$symbols.appex" | sort -u | tr '\n' ' ')"

    # The previews' recorded screen of Claude Code is for whoever draws the app, and no part of it.
    # Looked for in the program itself: `strings` leaves out a text that begins with another letter
    # than those of ASCII, as this one does.
    LC_ALL=C grep -qa 'not part of the demo' "$built/ZuttoMobile" ||
        fail "the texts of $built/ZuttoMobile cannot be read: they do not have the demo's"

    ! LC_ALL=C grep -qa 'Welcome to Claude Code' "$built/ZuttoMobile" ||
        fail "$built has the previews' recorded screen of Claude Code in it"

    # Nor is the page on which the rules for notifications are tried out.
    ! grep -qE 'RulesAndLogPage|EventRulesPage|MachineLogPage' "$symbols" &&
        ! LC_ALL=C grep -qa 'read why a notification came' "$built/ZuttoMobile" ||
        fail "$built has the page about the rules for notifications in it, which is a Debug build's alone"

    for entry in $absent; do
        case $entry in
        *:*) ;;
        *) continue ;;
        esac

        ! grep -q "${entry#*:}" "$symbols" ||
            fail "${entry%%:*} is built into the app: its license belongs into $licenses, and it no longer into check.sh's list of what is absent"
    done

    # The packages' own words, as they are at the revisions that were built.
    for package in $(pins "$engine/Package.resolved" | awk '{ print $1 }'); do
        file=$(license_of "$package")
        [ -n "$file" ] || continue

        checkout=$(find "$build/SourcePackages/checkouts" -maxdepth 1 -iname "$package")
        [ -n "$checkout" ] ||
            fail "there is no checkout of $package in $build/SourcePackages"

        # Each has two of the four.
        { cat "$checkout"/LICENSE "$checkout"/LICENSE.txt "$checkout"/NOTICE "$checkout"/NOTICE.txt 2> /dev/null || true; } | cmp -s - "$file" ||
            fail "$file is not what $checkout has as its LICENSE and NOTICE: put the two there, one behind the other"

        [ -f "$built/$(basename "$file")" ] ||
            fail "$built has no $(basename "$file")"
    done

    echo "check.sh: no cryptography but the system's is in it, and the license of every package that is"
}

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

# The access groups a program built for the Simulator is signed for, in their order, on one
# line. There is more than text behind them.
signed_access_groups() {
    xcrun segedit "$1" -extract __TEXT __entitlements - > "$build/entitlements"
    LC_ALL=C access_groups "$build/entitlements" | tr '\n' ' '
}

# What the extension in a built app says of itself, compared with the app.
check_built_extension() {
    local built=$1 identifier=$2
    local extension=$1/PlugIns/$notifications.appex
    local said group

    [ -d "$extension" ] ||
        fail "$built does not have $notifications.appex in its PlugIns: no message would be opened"

    said=$(/usr/libexec/PlistBuddy -c "Print CFBundleIdentifier" "$extension/Info.plist")
    [ "$said" = "$identifier.Notifications" ] ||
        fail "$extension is '$said', not $identifier.Notifications"

    said="$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$extension/Info.plist") $(/usr/libexec/PlistBuddy -c "Print CFBundleVersion" "$extension/Info.plist")"
    [ "$said" = "$version $build_number" ] ||
        fail "$extension says '$said', and the app is $version $build_number"

    said=$(/usr/libexec/PlistBuddy -c "Print NSExtension:NSExtensionPrincipalClass" "$extension/Info.plist")
    [ "$said" = "$notifications.NotificationService" ] ||
        fail "$extension begins with '$said', not $notifications.NotificationService"

    group=$(/usr/libexec/PlistBuddy -c "Print ZuttoPushGroup" "$extension/Info.plist")

    case $group in
    *"$identifier.push") ;;
    *) fail "$extension says the shared access group '$group'" ;;
    esac

    [ "$(/usr/libexec/PlistBuddy -c "Print ZuttoPushGroup" "$built/Info.plist")" = "$group" ] ||
        fail "$built and its extension say different shared access groups"

    [ "$(/usr/libexec/PlistBuddy -c "Print ZuttoOwnGroup" "$built/Info.plist")" = "${group%.push}" ] ||
        fail "$built does not say its own access group as the one it is entitled to: it would find none of its keys"

    # Only a signed build has its entitlements in it, and in the Simulator they are in the
    # program itself.
    case $built in
    *-iphonesimulator/*)
        said=$(signed_access_groups "$built/ZuttoMobile")
        [ "$said" = "${group%.push} $group " ] ||
            fail "$built is signed for the access groups '$said', and not for the app's own first and then the shared one: this phone's key would lie where the extension reads"

        said=$(signed_access_groups "$extension/$notifications")
        [ "$said" = "$group " ] ||
            fail "$extension is signed for the access groups '$said', and not for the shared one alone"
        ;;
    esac
}

# What a built app says of itself, compared with the project and the checkout.
check_built() {
    local built=$1 identifier=$2
    local said encryption file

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

    check_built_extension "$built" "$identifier"

    for file in check.sh commit.sh ZuttoMobile.entitlements; do
        [ ! -e "$built/$file" ] ||
            fail "$built has $file in it: the ZuttoMobile folder's entry in project.xcproj excludes it from the target"
    done

    plutil -lint -s "$built/PrivacyInfo.xcprivacy" > /dev/null 2>&1 ||
        fail "$built has no privacy manifest at its top, or one that cannot be read"

    encryption=$(/usr/libexec/PlistBuddy -c "Print ITSAppUsesNonExemptEncryption" "$built/Info.plist" 2> /dev/null || true)
    [ "$encryption" = false ] ||
        fail "$built says '$encryption' of its encryption, and not that it uses only what is exempt"

    echo "check.sh: $(basename "$(dirname "$built")") is $identifier, $version ($build_number), from ${said:-no checkout}"
}

# 2. The SSH package on the Mac, with the versions its Package.resolved has. What its
# tests print is kept in a log, of which the failures and the end are shown.
check_ssh_on_the_mac() {
    local log=$build/ssh-mac.log
    local halted=givenUpAndHaltedRightBehindItTheResetWasMade
    local halted_log=$build/ssh-mac-halted.log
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

    # The test that halts its own process, alone in one: the run above leaves it out.
    if ! ZUTTO_SSH_HALTS_ITSELF=1 xcrun swift test \
        --only-use-versions-from-resolved-file \
        --package-path "$ssh" \
        --scratch-path "$build/$ssh" \
        --filter "$halted" \
        > "$halted_log" 2>&1; then
        grep -E 'error: |recorded an issue|✘' "$halted_log" | sort -u | head -20 >&2 || true
        tail -20 "$halted_log" >&2
        fail "$ssh's test of an app that is halted behind giving a connection up fails: all of it is in $halted_log"
    fi

    if grep -qE "$halted.* passed" "$halted_log"; then
        echo "check.sh: $passed tests of $ssh passed on this Mac, with ${known:-0} known issues, and the one that halts its process"
    elif grep -qE "$halted.* skipped.*lists no TCP connections" "$halted_log"; then
        # macOS 27.3 (SystemSSHD.listsConnections): said, as such a run did not show
        # that a connection that was given up leaves the system nothing to send.
        echo "check.sh: $passed tests of $ssh passed on this Mac, with ${known:-0} known issues"
        echo "check.sh:   NOT run: the tests that look for what the system has left of a connection, as this macOS lists none to them"
    else
        fail "$ssh's test of an app that is halted behind giving a connection up did not run: $halted_log"
    fi

    # A Mac without a Secure Enclave, a virtual one, leaves those tests out: said, as
    # such a run did not show that a key of the Secure Enclave logs in.
    grep -q 'Suite SecureEnclaveTests passed' "$log" ||
        echo "check.sh:   NOT run: the tests with a key of the Secure Enclave, which this Mac does not have"

    if [ "${known:-0}" -gt 0 ]; then
        { grep -E 'recorded a known issue' "$log" || true; } | sed 's/^[^T]*Test /check.sh:   known: /' | cut -c1-220 | sort -u
    fi
}

check_ssh_on_the_mac

# The engine on the Mac, with the versions its Package.resolved has: its tests on
# fakes, and those that log in to an sshd of their own. Then the engine alone in the
# Swift 6 language mode, a warning being an error in both.
check_engine_on_the_mac() {
    local log=$build/engine-mac.log
    local passed suite

    echo "== $engine and its tests on this Mac, with an sshd of their own"

    if ! ZUTTO_WARNINGS_FAIL=1 xcrun swift test \
        --only-use-versions-from-resolved-file \
        --package-path "$engine" \
        --scratch-path "$build/$engine" \
        > "$log" 2>&1; then
        grep -E 'error: |recorded an issue|✘' "$log" | sort -u | head -60 >&2 || true
        tail -20 "$log" >&2
        fail "$engine does not build without a warning, or its tests fail: all of it is in $log"
    fi

    passed=$(sed -n 's/.*Test run with \([0-9][0-9]*\) tests\{0,1\} in .* passed.*/\1/p' "$log" | awk '{ sum += $1 } END { print sum + 0 }')

    [ "$passed" -gt 0 ] ||
        fail "$engine's test run passed without a test: $log"

    for suite in RealLoginTests RealConnectionTests; do
        grep -q "Suite $suite passed" "$log" ||
            fail "$engine's tests against an sshd of their own did not run ($suite): $log"
    done

    grep -q 'Suite DeviceKeysTests passed' "$log" ||
        fail "$engine's test that no software key is used outside the Simulator did not run: $log"

    # Zutto's own agent is no part of this package, and is built by Xcode: the tests
    # that follow one run with the program whoever checks names.
    if [ -n "${ZUTTO_ENGINE_AGENT:-}" ]; then
        grep -q 'Suite RealAgentTests passed' "$log" ||
            fail "$engine's tests against Zutto's own agent did not run with $ZUTTO_ENGINE_AGENT: $log"
    else
        echo "check.sh: $engine's tests against Zutto's own agent were LEFT OUT: ZUTTO_ENGINE_AGENT names no zutto-session built for this Mac"
    fi

    echo "check.sh: $passed tests of $engine passed on this Mac"

    log=$build/engine-swift6.log

    if ! ZUTTO_WARNINGS_FAIL=1 ZUTTO_SWIFT_6=1 xcrun swift build \
        --only-use-versions-from-resolved-file \
        --package-path "$engine" \
        --scratch-path "$build/$engine-swift6" \
        > "$log" 2>&1; then
        grep -E 'error: ' "$log" | sort -u | head -60 >&2 || true
        tail -20 "$log" >&2
        fail "$engine does not build without a warning in the Swift 6 language mode: all of it is in $log"
    fi

    echo "check.sh: $engine builds in the Swift 6 language mode too"
}

check_engine_on_the_mac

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
    echo "== The app and its tests, Debug, in the Simulator ($destination), with $ssh's and $engine's"

    # With the walks through the screens where there is little room (RoomUITests), which the
    # test action leaves out by itself. A test that hangs is ended: ten minutes are far more
    # than the slowest takes on a busy Mac.
    TEST_RUNNER_ZUTTO_ROOM=1 xcode simulator test -scheme ZuttoMobile -destination "$destination" -parallel-testing-enabled NO \
        -test-timeouts-enabled YES -default-test-execution-time-allowance 600

    # Four bundles ran, the app's tests, the SSH package's and the engine's two, each
    # with a line of its own, and none ran no test: a bundle whose tests were all left
    # out passes too.
    runs=$(sed -n 's/.*Test run with \([0-9][0-9]*\) tests\{0,1\} in .* passed.*/\1/p' "$build/simulator.log")
    passed=$(printf '%s\n' "$runs" | awk '{ sum += $1 } END { print sum + 0 }')

    [ "$(printf '%s\n' "$runs" | grep -c .)" -ge 4 ] && ! printf '%s\n' "$runs" | grep -qx 0 ||
        fail "the app's tests, $ssh's and $engine's two bundles did not each run a test and pass: $build/simulator.log"

    # The app that hosted its tests was started on made-up data, which one of them
    # says: a test run never reads a keychain or connects to a person's machines.
    grep -q 'Suite ZuttoMobileAppTests passed' "$build/simulator.log" ||
        fail "the app's test that it was started on made-up data, ZuttoMobileAppTests, did not run and pass in the Simulator: $build/simulator.log"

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

    # And every suite of the engine's that is not the Mac's alone, the terminal
    # library's among them.
    engine_suites=

    for suite in "$engine"/Tests/*/*Tests.swift; do
        ! grep -qE '^#if (os\(macOS\)|!targetEnvironment\(simulator\))' "$suite" || continue

        suite=$(basename "$suite" .swift)

        grep -q "Suite $suite passed" "$build/simulator.log" ||
            fail "$engine's suite $suite did not run and pass in the Simulator: $build/simulator.log"

        engine_suites="${engine_suites:+$engine_suites, }$suite"
    done

    echo "check.sh: $passed tests passed in the Simulator, the app's, $ssh's and $engine's ($(printf '%s' "$runs" | tr '\n' '+')): $ssh_suites, $engine_suites"

    check_built "$build/Build/Products/Debug-iphonesimulator/ZuttoMobile.app" "$debug_identifier"

    echo "== The engine's test app in the Simulator, with the tests it hosts"

    xcode demo test -scheme "$demo" -destination "$destination" -parallel-testing-enabled NO -only-testing:"$demo_tests"

    demo_suites=

    for suite in "$demo_tests"/*Tests.swift; do
        suite=$(basename "$suite" .swift)

        grep -q "Suite $suite passed" "$build/demo.log" ||
            fail "$demo_tests's suite $suite did not run and pass in the Simulator: $build/demo.log"

        demo_suites="${demo_suites:+$demo_suites, }$suite"
    done

    [ -d "$build/Build/Products/Debug-iphonesimulator/$demo.app/PlugIns/$demo_tests.xctest" ] &&
        [ -d "$build/Build/Products/Debug-iphonesimulator/$demo_ui_tests-Runner.app" ] ||
        fail "the build left the test app without the tests it hosts, or without the tests that drive it"

    echo "check.sh: $demo passed the tests it hosts ($demo_suites); $demo_ui_tests, which leaves the app and comes back, was built and NOT run, as it needs an sshd and Zutto's agent started for it ($engine/Tools/test-sshd.sh, test-agent.sh; test-terminal.sh starts both for the terminal's tests)"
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

check_what_is_in_it "$build/Build/Products/Release-iphoneos/ZuttoMobile.app"

echo "== The engine's test app for an iPhone, Release, unsigned"

xcode demo-iphone build -scheme "$demo (Release)" -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO

[ -d "$build/Build/Products/Release-iphoneos/$demo.app" ] ||
    fail "the build left no $demo.app for an iPhone"

built=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$build/Build/Products/Release-iphoneos/$demo.app/Info.plist" 2> /dev/null || true)

[ "$built" = "$demo_release_identifier" ] ||
    fail "the test app built for an iPhone is '$built', not $demo_release_identifier"

echo "check.sh: Release-iphoneos of the test app is $built"

echo "check.sh: the app is as it has to be"
