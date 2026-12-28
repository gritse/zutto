#!/bin/bash
#
# Runs the app's UI tests that connect for real (ZuttoMobileUITests/*LiveUITests.swift), on
# a Mac: the app in a Simulator, over a network that fails when a test tells it to, to
# an sshd and Zutto's agent of the tests' own.
#
#   ZuttoEngine/Tools/test-app.sh [<an iPhone>] [<an argument for xcodebuild>...]
#
# The iPhone is a model as `xcrun simctl list devicetypes` names it, "iPhone 17" without
# one. An argument such as -only-testing:ZuttoMobileUITests/ConnectionLiveUITests/<test>
# takes the place of all of them.
#
# It touches nothing of anybody's. It makes a Simulator, with no machine and no key in it and
# ten pictures of noise to send, and deletes it at the end; the tests refuse to run in any
# other. The app has one machine there, the network of test-network.py on 127.0.0.1, which
# leads to test-terminal.sh's sshd: its home folder is empty but for the way to an agent on
# a socket and with a catalog of the tests' own. So whichever Zuttos the build of the app
# reaches, a Debug Zutto's or the person's, it finds that agent and no other. For a machine
# that is edited to another address there is another computer beside it, made in the same way,
# with a network, a host key and a catalog of its own.
#
# ZUTTO_ENGINE_AGENT names a zutto-session built for this Mac, as for check.sh; without it
# the script builds one. ZUTTO_IOS_BUILD is the folder to build in, .build/ZuttoMobile in
# the repository without it. The log and the result are there, live.log and
# live.xcresult. ZUTTO_LIVE_LIMIT says after how many seconds a run that hangs is ended,
# 3600 without it. The plain test action of the scheme ZuttoMobile leaves these tests out.

set -uo pipefail

repository=$(cd "$(dirname "$0")/../.." && pwd)
tools=$repository/ZuttoEngine/Tools
build=${ZUTTO_IOS_BUILD:-"$repository/.build/ZuttoMobile"}
limit=${ZUTTO_LIVE_LIMIT:-3600}
phone="iPhone 17"

case ${1:-} in
'' | -*) ;;
*)
    phone=$1
    shift
    ;;
esac

chosen=no

for word in "$@"; do
    case $word in
    -only-testing:*) chosen=yes ;;
    esac
done

unset XCODE_XCCONFIG_FILE
cd "$repository" || exit 1

if [ $chosen = no ]; then
    for suite in ZuttoMobileUITests/*LiveUITests.swift; do
        set -- "$@" "-only-testing:${suite%.swift}"
    done
fi

mkdir -p "$build"

fail() {
    echo "test-app.sh: $1" >&2
    exit 1
}

# The app looks for a zutto-session where the Mac's sshd finds programs, before it looks in
# the home folder that has the tests' own.
shell=$(dscl . -read "/Users/$(id -un)" UserShell 2> /dev/null | awk '{ print $2 }')

[ -x "$shell" ] || fail "this account's shell is not found, so nobody knows which zutto-session a login on this Mac finds"

found=$(env -i HOME=/var/empty PATH=/usr/bin:/bin:/usr/sbin:/sbin "$shell" -c 'command -v zutto-session')

[ -z "$found" ] || fail "a login on this Mac finds $found, which the app would take for the tests' agent"

own=$(mktemp -d /tmp/zutto-l-XXXXXX) || exit 73
device=
terminal=
network=
other_terminal=
other_network=
paster=
run=

# Ends the run, at once when it does not end in 15 s by itself.
end_run() {
    [ -n "$run" ] || return 0
    kill $run 2> /dev/null

    for _ in $(seq 1 15); do
        kill -0 $run 2> /dev/null || return 0
        sleep 1
    done

    kill -9 $run 2> /dev/null
}

end() {
    trap '' EXIT HUP INT TERM
    end_run
    kill $paster 2> /dev/null

    for each in $network $other_network $terminal $other_terminal; do
        { kill "$each" && wait "$each"; } 2> /dev/null
    done

    if [ -n "$device" ]; then
        xcrun simctl shutdown "$device" 2> /dev/null
        xcrun simctl delete "$device"
    fi

    rm -rf "$own"
}

trap end EXIT
trap 'exit 1' HUP INT TERM

packages=(-project Zutto.xcodeproj -derivedDataPath "$build" -disableAutomaticPackageResolution -skipPackagePluginValidation)

agent=${ZUTTO_ENGINE_AGENT:-}

if [ -z "$agent" ]; then
    echo "== zutto-session for this Mac"

    xcodebuild build "${packages[@]}" -scheme zutto-session -configuration Debug -destination 'platform=macOS,arch=arm64' \
        CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= > "$build/live-agent.log" 2>&1 ||
        fail "zutto-session was not built: $build/live-agent.log"

    agent=$build/Build/Products/Debug/zutto-session
fi

[ -x "$agent" ] || fail "$agent is no zutto-session"

# Four ports that nothing listens on now.
ports=$(python3 -c '
import socket

taken = [socket.socket() for _ in range(4)]

for each in taken:
    each.bind(("127.0.0.1", 0))

print(*[each.getsockname()[1] for each in taken])
')
read -r sshd_port port other_sshd_port other_port <<< "$ports"

# Waits until a file has a line that begins with a word.
said() {
    local tries=0

    until grep -q "^$2" "$1" 2> /dev/null; do
        tries=$((tries + 1))
        [ $tries -le 300 ] || fail "no '$2' in $(cat "$1")"
        sleep 0.1
    done
}

# Each runs until its standard input ends: a pipe that this script holds open.
mkfifo "$own/terminal-in" "$own/network-in"
exec 7<> "$own/terminal-in" 8<> "$own/network-in"

"$tools/test-terminal.sh" "$own/m" "$sshd_port" "$agent" < "$own/terminal-in" > "$own/terminal" 2>&1 7>&- 8>&- &
terminal=$!
said "$own/terminal" ready

"$tools/test-terminal.sh" "$own/o" "$other_sshd_port" "$agent" < "$own/terminal-in" > "$own/other-terminal" 2>&1 7>&- 8>&- &
other_terminal=$!
said "$own/other-terminal" ready

"$tools/test-network.py" "$own/net" "$port" "$sshd_port" < "$own/network-in" > "$build/live-network.log" 2>&1 7>&- 8>&- &
network=$!

"$tools/test-network.py" "$own/other-net" "$other_port" "$other_sshd_port" < "$own/network-in" > "$build/live-other-network.log" 2>&1 7>&- 8>&- &
other_network=$!

for _ in $(seq 1 100); do
    [ -e "$own/net/state" ] && [ -e "$own/other-net/state" ] && break
    sleep 0.1
done

[ -e "$own/net/state" ] || fail "the network does not run: $(cat "$build/live-network.log")"
[ -e "$own/other-net/state" ] || fail "the other computer's network does not run: $(cat "$build/live-other-network.log")"

# Not one that is a single phone's, as "iOS-27-2-iPhone19-4" is: no other can be made with it.
runtime=$(xcrun simctl list runtimes | awk '/^iOS (2[7-9]|[3-9][0-9])/ && $NF ~ /\.iOS-[0-9-]+$/ { id = $NF } END { print id }')
device=$(xcrun simctl create "Zutto's live tests" "$phone" "$runtime") ||
    fail "no Simulator was made: is '$phone' a model that xcrun simctl list devicetypes names?"
xcrun simctl bootstatus "$device" -b > /dev/null

# Ten pictures to send, the newest photos the Simulator has: noise, which nothing makes
# smaller, so that each takes a while over a slow network.
python3 - "$own/pictures" <<'PICTURES' || fail "the pictures were not made"
import os
import struct
import sys
import zlib

side = 500


def chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))


os.mkdir(sys.argv[1])

for number in range(10):
    rows = b"".join(b"\0" + os.urandom(side * 3) for _ in range(side))

    with open(os.path.join(sys.argv[1], f"{number}.png"), "wb") as file:
        file.write(b"\x89PNG\r\n\x1a\n")
        file.write(chunk(b"IHDR", struct.pack(">IIBBBBB", side, side, 8, 2, 0, 0, 0)))
        file.write(chunk(b"IDAT", zlib.compress(rows, 0)))
        file.write(chunk(b"IEND", b""))
PICTURES
xcrun simctl addmedia "$device" "$own"/pictures/*.png || fail "the pictures were not put into the Simulator"

# Plays the person who copied the app's key and pastes it on the machine: a test asks for it
# with a file, as it may not read what another app copied.
#
# And when this script was killed without a chance to end anything, it ends the run and the
# Simulator. The sshd, the agent and the network end by themselves, as their pipes close.
(
    trap '' HUP INT

    while kill -0 $$ 2> /dev/null; do
        # What was copied can take a moment to be there, in a Simulator that has just begun.
        if [ -e "$own/m/ui/copied" ] && key=$(xcrun simctl pbpaste "$device" | grep '^ecdsa-sha2-nistp256 '); then
            printf '%s\n' "$key" >> "$own/m/sshd/authorized_keys"
            rm -f "$own/m/ui/copied"
        fi

        sleep 0.3
    done

    [ ! -s "$own/run" ] || kill -9 "$(cat "$own/run")" 2> /dev/null
    xcrun simctl shutdown "$device" 2> /dev/null
    xcrun simctl delete "$device"
    sleep 3
    rm -rf "$own"
) > /dev/null 2>&1 7>&- 8>&- &
paster=$!

while IFS= read -r line; do
    case $line in
    TEST_RUNNER_*=*) export "${line?}" ;;
    esac
done < "$own/terminal"

while IFS= read -r line; do
    case $line in
    TEST_RUNNER_ZUTTO_*=*) export "TEST_RUNNER_ZUTTO_OTHER_${line#TEST_RUNNER_ZUTTO_}" ;;
    esac
done < "$own/other-terminal"

export TEST_RUNNER_ZUTTO_LIVE_PORT=$port
export TEST_RUNNER_ZUTTO_LIVE_NETWORK=$own/net
export TEST_RUNNER_ZUTTO_OTHER_LIVE_PORT=$other_port
export TEST_RUNNER_ZUTTO_OTHER_LIVE_NETWORK=$own/other-net
export TEST_RUNNER_ZUTTO_LIVE_DEVICE=$device
export TEST_RUNNER_ZUTTO_LIVE_PICTURE=$(($(wc -c < "$own/pictures/0.png")))

echo "== The app's tests over a real connection, on an $phone"

rm -rf "$build/live.xcresult"

xcodebuild test "${packages[@]}" -scheme ZuttoMobile -destination "platform=iOS Simulator,id=$device" \
    -resultBundlePath "$build/live.xcresult" -parallel-testing-enabled NO \
    -test-timeouts-enabled YES -default-test-execution-time-allowance 300 \
    CODE_SIGN_IDENTITY=- "$@" > "$build/live.log" 2>&1 7>&- 8>&- &
run=$!
echo $run > "$own/run"

for _ in $(seq 1 "$limit"); do
    kill -0 $run 2> /dev/null || break
    sleep 1
done

if kill -0 $run 2> /dev/null; then
    echo "test-app.sh: ended after $limit s: something hangs" >&2
    end_run
fi

wait $run
status=$?
run=

grep -E "error: |Test [Cc]ase .*(passed|failed|skipped)" "$build/live.log" | sed "s|$repository/||" | cut -c1-300 | sort -u

# A run in which every test was left out passes too.
if [ $status = 0 ] && ! grep -qE "Test [Cc]ase .*passed" "$build/live.log"; then
    echo "test-app.sh: no test ran: $build/live.log" >&2
    status=1
fi

[ $status = 0 ] || echo "test-app.sh: failed: $build/live.log, $build/live.xcresult, and what the network did in $build/live-network.log" >&2

exit $status
