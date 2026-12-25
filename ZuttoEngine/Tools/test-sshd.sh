#!/bin/sh
#
# An sshd to test logins against, for the engine's tests on a Mac and for its test app
# in the Simulator, which reaches the Mac's 127.0.0.1.
#
#   ZuttoEngine/Tools/test-sshd.sh <folder> <port> [<a line of sshd_config>...]
#
# It starts the Mac's own /usr/sbin/sshd as the current user on the port of 127.0.0.1,
# with a configuration, a host key and an authorized_keys of its own in the folder,
# which it makes and which must not be there yet. It reads nothing of the system's
# sshd or of ~/.ssh, and writes nothing there. Nobody can log in until a key's line is
# written into <folder>/authorized_keys. Each further argument is a line of the
# configuration, before the script's own: the first line that sets an option counts,
# so a test has a server that takes one program a connection with "MaxSessions 1".
#
# Whoever logs in has <folder>/home as their home folder, which is empty: so the
# machine a test reaches has nothing of the person's own, no program in their
# ~/.local/bin and no Zutto of theirs, and has what the test puts there, as Zutto's
# agent in <folder>/home/.local/bin. What such an agent keeps elsewhere, and whether it
# runs on, is its own: whoever starts one ends it.
#
# Once sshd listens it says so in one line, "listening <port> <fingerprint>", the
# fingerprint being the host key's as ssh-keygen prints it, and its process is named
# in <folder>/sshd.pid, under which a test finds its connections. It then runs until its
# standard input ends, so a test holds it by a pipe and a person by the terminal
# (Control-D), or until it is told to end (SIGTERM): then it ends sshd and every
# process sshd started, and removes the folder with whatever a test put into it. It
# ignores the signals that end a test run from the keyboard, so that it still does so
# when the run was interrupted, as its pipe closes then.

set -u

folder=${1:-}
port=${2:-}

case $port in
'' | *[!0-9]*) folder= ;;
esac

if [ -z "$folder" ] || [ -e "$folder" ]; then
    echo "usage: test-sshd.sh <a folder that is not there yet> <port> [<a line of sshd_config>...]" >&2
    exit 64
fi

shift 2

trap '' HUP INT

mkdir -m 700 "$folder" || exit 73
mkdir -m 700 "$folder/home" || exit 73

if ! ssh-keygen -q -t ed25519 -N "" -C "" -f "$folder/host_ed25519"; then
    rm -rf "$folder"
    exit 70
fi

: > "$folder/authorized_keys"
chmod 600 "$folder/authorized_keys"

for line in "$@"; do
    printf '%s\n' "$line"
done > "$folder/sshd_config"

cat >> "$folder/sshd_config" <<CONFIG
Port $port
ListenAddress 127.0.0.1
HostKey $folder/host_ed25519
PidFile none
AuthorizedKeysFile $folder/authorized_keys
SetEnv HOME=$folder/home
PubkeyAuthentication yes
PasswordAuthentication no
KbdInteractiveAuthentication no
UsePAM no
StrictModes no
PermitUserRC no
PerSourcePenalties no
MaxStartups 100
LogLevel DEBUG1
CONFIG

( trap - HUP INT; exec /usr/sbin/sshd -D -e -f "$folder/sshd_config" 2>> "$folder/sshd.log" ) &
sshd=$!
reader=
echo $sshd > "$folder/sshd.pid"

# Every process below one, each named before what it started: the function calls
# itself, so what it loops over is its own.
descendants() {
    local child

    for child in $(pgrep -P "$1"); do
        echo "$child"
        descendants "$child"
    done
}

end() {
    started=$(descendants $sshd)
    kill $sshd $started $reader 2> /dev/null
    sleep 0.2
    kill -9 $sshd $started 2> /dev/null
    wait $sshd 2> /dev/null
    rm -rf "$folder"
}

trap 'end; exit 0' TERM

tries=0

until grep -q "Server listening on 127.0.0.1 port $port" "$folder/sshd.log" 2> /dev/null; do
    tries=$((tries + 1))

    if [ $tries -gt 500 ] || ! kill -0 $sshd 2> /dev/null; then
        echo "test-sshd.sh: sshd does not listen on port $port:" >&2
        cat "$folder/sshd.log" >&2
        end
        exit 69
    fi

    sleep 0.01
done

echo "listening $port $(ssh-keygen -lf "$folder/host_ed25519.pub" | cut -d ' ' -f 2)"

# The end of the input is waited for beside the script, so that being told to end is
# heard meanwhile.
cat <&0 > /dev/null &
reader=$!
wait $reader

end
exit 0
