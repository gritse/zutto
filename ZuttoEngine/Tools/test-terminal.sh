#!/bin/sh
#
# What the test app's tests of a tab's terminal need on the Mac
# (ZuttoEngineDemoUITests/TerminalUITests), for whoever runs them and for whoever
# tries a tab's terminal by hand in the Simulator: an sshd (test-sshd.sh), behind it
# Zutto's agent whose sessions run a shell (test-agent.sh), a note of every connection
# the phone makes to a session, and another window that takes a session when asked.
#
#   ZuttoEngine/Tools/test-terminal.sh <folder> <port> <zutto-session>
#
# The folder is made, and must not be there yet; the program is a zutto-session built
# for this Mac, as Xcode's target of that name is. In the folder:
#
#   sshd/      the sshd's own folder, with authorized_keys, and asked and answered,
#              the agent's; and home/zutto-images, the files of the messages the
#              phone sent
#   ui/        what the tests read and write, their ZUTTO_UI_FOLDER. A session's shell
#              starts there, so what a test has it write lands there. `attaches` has a
#              line for each connection the phone made to a session, the session's
#              socket: the phone runs the machine's zutto-session for each, and here
#              that is a script which notes it and hands on. `connections` says
#              how many connections the sshd has now, counted as its processes
#              five times a second: its log says no end of one that was cut. A
#              file `take` with a session's id in it has another window take that
#              session for twenty seconds, in a size of its own, and is removed
#              when it did.
#
# Once everything runs it prints the tests' environment, a line each as xcodebuild
# hands it on to them (TEST_RUNNER_ZUTTO_SSHD_PORT=... and so on), and then "ready".
# It runs until its standard input ends or it is told to end (SIGTERM): then it ends
# what it started, each by its process, and removes the folder.

set -u

folder=${1:-}
port=${2:-}
program=${3:-}
tools=$(cd "$(dirname "$0")" && pwd)
window=$tools/../../ZuttoRelay/Tools/window.py

case $port in
'' | *[!0-9]*) folder= ;;
esac

if [ -z "$folder" ] || [ -e "$folder" ] || [ ! -x "$program" ]; then
    echo "usage: test-terminal.sh <a folder that is not there yet> <port> <a zutto-session built for this Mac>" >&2
    exit 64
fi

trap '' HUP INT

mkdir -p "$folder/ui" || exit 73
folder=$(cd "$folder" && pwd)
ui=$folder/ui
sshd=
agent=
taker=
counter=
reader=

end() {
    kill $taker $counter $reader 2> /dev/null
    [ -z "$agent" ] || kill $agent 2> /dev/null
    [ -z "$agent" ] || wait $agent 2> /dev/null
    [ -z "$sshd" ] || kill $sshd 2> /dev/null
    [ -z "$sshd" ] || wait $sshd 2> /dev/null
    rm -rf "$folder"
}

trap 'end; exit 0' TERM

# Waits until a file has a line that begins with a word.
said() {
    tries=0

    until grep -q "^$2" "$1" 2> /dev/null; do
        tries=$((tries + 1))

        if [ $tries -gt 300 ]; then
            echo "test-terminal.sh: no '$2' in $1" >&2
            end
            exit 69
        fi

        sleep 0.1
    done
}

# The machine's zutto-session, which notes the session of each attach and hands on.
cat > "$folder/zutto-session" <<WORDS
#!/bin/sh
if [ "\${1:-}" = attach ]; then
    echo "\${2:-}" >> "$ui/attaches"
fi
exec "$program" "\$@"
WORDS
chmod 755 "$folder/zutto-session"

# What a session runs: a shell with a prompt of its own, in the tests' folder. Its cursor
# stands still, as a UI test waits a minute for one that blinks before each thing it does.
cat > "$folder/shell.sh" <<WORDS
#!/bin/sh
export PS1='\$ '
export HISTFILE=/dev/null
printf '\\033[2 q'
cd "$ui"
exec /bin/sh -i
WORDS
chmod 755 "$folder/shell.sh"

: > "$ui/attaches"
mkfifo "$folder/sshd-in" "$folder/agent-in"

# A file of a message is kept in the machine's folder for temporary files. The Mac's sshd
# names the account's own to every login, whatever SetEnv says, so this names another and
# then has the account's shell run what the login asked for. The files are in the server's
# folder then, and go with it.
cat > "$folder/login.sh" <<WORDS
#!/bin/sh
export TMPDIR="$folder/sshd/home"
if [ -n "\${SSH_ORIGINAL_COMMAND:-}" ]; then
    exec "\$SHELL" -c "\$SSH_ORIGINAL_COMMAND"
fi
exec "\$SHELL" -l
WORDS
chmod 755 "$folder/login.sh"

"$tools/test-sshd.sh" "$folder/sshd" "$port" "ForceCommand '$folder/login.sh'" < "$folder/sshd-in" > "$folder/sshd-said" 2>&1 &
sshd=$!
exec 7> "$folder/sshd-in"
said "$folder/sshd-said" listening

"$tools/test-agent.sh" "$folder/sshd" "$folder/zutto-session" "$folder/shell.sh" < "$folder/agent-in" > "$folder/agent-said" 2>&1 &
agent=$!
exec 8> "$folder/agent-in"
said "$folder/agent-said" agent

# Another window, when a test asks for one: it takes the session named in `take`, by
# the socket the phone attached to last, and lets go after a while.
(
    trap - HUP INT

    while :; do
        if [ -s "$ui/take" ]; then
            socket=$(grep -F "$(cat "$ui/take")" "$ui/attaches" | tail -1)

            if [ -n "$socket" ]; then
                printf 'resize 60 20\nattach\nwait 20\nclose\n' |
                    python3 "$window" --local "$program" "$socket" > "$folder/window-said" 2>&1
            fi

            rm -f "$ui/take"
        fi

        sleep 0.2
    done
) &
taker=$!

# The connections the sshd has: a process of its own for each, below the one that
# listens.
(
    trap - HUP INT

    while :; do
        pgrep -P "$(cat "$folder/sshd/sshd.pid")" | wc -l | tr -d ' ' > "$folder/connections"
        mv "$folder/connections" "$ui/connections"
        sleep 0.2
    done
) &
counter=$!

echo "TEST_RUNNER_ZUTTO_SSHD_PORT=$port"
echo "TEST_RUNNER_ZUTTO_SSHD_USER=$(id -un)"
echo "TEST_RUNNER_ZUTTO_SSHD_FINGERPRINT=$(sed -n 's/^listening [0-9]* //p' "$folder/sshd-said")"
echo "TEST_RUNNER_ZUTTO_SSHD_KEYS=$folder/sshd/authorized_keys"
echo "TEST_RUNNER_ZUTTO_SSHD_ASKED=$folder/sshd/asked"
echo "TEST_RUNNER_ZUTTO_UI_FOLDER=$ui"
echo "ready"

# The end of the input is waited for beside the script, so that being told to end is
# heard meanwhile.
cat <&0 > /dev/null &
reader=$!
wait $reader

exec 8>&-
exec 7>&-
end
exit 0
