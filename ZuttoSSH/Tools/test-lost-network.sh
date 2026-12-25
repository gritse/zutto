#!/bin/bash
#
# Runs the tests of a connection whose network went without a word (GivenUpLinkTests),
# which the package's ordinary run leaves out: they drop what the loopback carries for
# the port of the test's own sshd with the Mac's packet filter, which needs root.
#
#   ZuttoSSH/Tools/test-lost-network.sh [a folder to build in]
#
# Only on a Mac that is there for tests, whose sudo asks nothing: while it runs, the
# packet filter is on for the whole Mac. It changes none of the Mac's rules. Its own
# are in an anchor under com.apple/, which the rules a Mac comes with call already,
# name the loopback and one port, and are there only while a test has them. When the
# tests are over, however they ended, the anchor is emptied and the filter is let go
# of, so that it is off again unless somebody else had it on.

set -euo pipefail

package=$(cd "$(dirname "$0")/.." && pwd)
scratch=${1:-"$package/.build"}
anchor=com.apple/zutto-ssh-tests
token=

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

put_back() {
    sudo -n pfctl -q -a "$anchor" -F all 2> /dev/null || true

    if [ -n "$token" ]; then
        sudo -n pfctl -q -X "$token" 2> /dev/null || true
    fi
}

trap put_back EXIT
trap 'exit 130' INT TERM HUP

token=$(sudo -n pfctl -E 2>&1 | sed -n 's/^Token : //p')

[ -n "$token" ] || {
    echo "test-lost-network.sh: the packet filter could not be switched on" >&2
    exit 1
}

ZUTTO_SSH_PF_ANCHOR=$anchor xcrun swift test \
    --only-use-versions-from-resolved-file \
    --package-path "$package" \
    --scratch-path "$scratch" \
    --filter GivenUpLinkTests
