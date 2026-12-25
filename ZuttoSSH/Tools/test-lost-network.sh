#!/bin/bash
#
# Runs the tests of a connection whose network went without a word (GivenUpLinkTests),
# which the package's ordinary run leaves out: they drop what the loopback carries for
# the port of the test's own sshd with the Mac's packet filter, which needs root. And
# with them the test of an app that is halted right behind giving a connection up,
# which halts its own process for a moment: this run has that suite alone, so no other
# test stands still with it.
#
#   ZuttoSSH/Tools/test-lost-network.sh [a folder to build in]
#
# Only on a Mac that is there for tests, whose sudo asks nothing: while it runs, the
# packet filter is on for the whole Mac. It changes none of the Mac's rules. Its own
# are in an anchor under com.apple/, which the rules a Mac comes with call already,
# name the loopback and one port, and are there only while a test has them. The
# anchor has one name for every run, as macOS keeps the name of an anchor that was
# emptied until it restarts, and a name for each run would leave one behind each
# time; so one run at a time has it, which a lock beside the temporary files holds,
# and a second run says so and ends. The anchor is emptied before the tests and when
# they are over, however they ended, and the filter is let go of then, so that it is
# off again unless somebody else had it on.
#
# A run that was killed outright leaves its rules, the filter on and its lock. By
# hand:
#
#   sudo pfctl -a com.apple/zutto-ssh-tests -s rules      what is left of the rules
#   sudo pfctl -a com.apple/zutto-ssh-tests -F all
#   sudo pfctl -s References                              who holds the filter on
#   sudo pfctl -X <token>
#   rmdir "${TMPDIR:-/tmp}/zutto-ssh-tests.lock"          after its pid file

set -euo pipefail

package=$(cd "$(dirname "$0")/.." && pwd)
scratch=${1:-"$package/.build"}
anchor=com.apple/zutto-ssh-tests
lock=${TMPDIR:-/tmp}/zutto-ssh-tests.lock
token=
holds_lock=no

[ "$(uname -s)" = Darwin ] || {
    echo "test-lost-network.sh: only a Mac has the packet filter these tests use" >&2
    exit 1
}

sudo -n true 2> /dev/null || {
    echo "test-lost-network.sh: sudo asks for a password here, and the tests cannot answer" >&2
    exit 1
}

sudo -n pfctl -s rules 2> /dev/null | grep -q '^anchor "com.apple/\*"' || {
    echo "test-lost-network.sh: this Mac's packet filter does not call the anchors under com.apple/, and its rules are not changed for a test" >&2
    exit 1
}

# One run at a time: the lock is a folder, which only one can make, with the number
# of the process that has it. One whose process is gone is taken over.
take_lock() {
    local holder

    if ! mkdir "$lock" 2> /dev/null; then
        holder=$(cat "$lock/pid" 2> /dev/null || true)

        if [ -n "$holder" ] && kill -0 "$holder" 2> /dev/null; then
            echo "test-lost-network.sh: another run has the anchor (process $holder): one at a time" >&2
            exit 1
        fi

        rm -f "$lock/pid"
        rmdir "$lock" 2> /dev/null || true
        mkdir "$lock"
    fi

    echo $$ > "$lock/pid"
    holds_lock=yes
}

put_back() {
    [ $holds_lock = yes ] || return 0

    sudo -n pfctl -q -a "$anchor" -F all 2> /dev/null || true

    if [ -n "$token" ]; then
        sudo -n pfctl -q -X "$token" 2> /dev/null || true
    fi

    rm -f "$lock/pid"
    rmdir "$lock" 2> /dev/null || true
}

trap put_back EXIT
trap 'exit 130' INT TERM HUP

take_lock

# Nothing of an earlier run is left to act.
sudo -n pfctl -q -a "$anchor" -F all 2> /dev/null || true

token=$(sudo -n pfctl -E 2>&1 | sed -n 's/^Token : //p')

[ -n "$token" ] || {
    echo "test-lost-network.sh: the packet filter could not be switched on" >&2
    exit 1
}

ZUTTO_SSH_PF_ANCHOR=$anchor ZUTTO_SSH_HALTS_ITSELF=1 xcrun swift test \
    --only-use-versions-from-resolved-file \
    --package-path "$package" \
    --scratch-path "$scratch" \
    --filter GivenUpLinkTests
