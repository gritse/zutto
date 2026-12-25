#!/bin/sh
#
# Zutto's agent for a test sshd (test-sshd.sh), for the engine's test app in the
# Simulator and for whoever tries the engine by hand: the machine behind that sshd
# then has a Zutto, of the test's own.
#
#   ZuttoEngine/Tools/test-agent.sh <the sshd's folder> <zutto-session> [<a program a session runs>]
#
# The program is a zutto-session built for this Mac, as Xcode's target of that name is.
# The script starts it as an agent on a socket and with a catalog of its own, in a
# folder of its own under /tmp, short, as a socket's path holds 103 bytes: no Zutto
# that is installed, no agent of anybody's and no session of theirs is touched. Into
# the sshd's home folder it puts a zutto-session as a person installs one on a Linux
# machine, which hands the agent's words on to that agent, so the app reaches it with
# the line it runs on any Linux machine.
#
# A session of this agent runs no shell of the account's but a program that names its
# terminal "building", reports that it needs the person, as Claude Code does, and
# stays: so a tab has a title and a signal without anybody typing. With a third
# argument a session runs that program instead, as a script that ends in a shell, for
# whoever tries a tab's terminal. Either has a home folder of its own, empty, in the
# agent's folder: nothing of the person's shell setup is read or written.
#
# What another Zutto would ask of the agent is written into <the sshd's folder>/asked,
# a request a line, as the catalog's protocol has them: each line is asked as it is
# written, and what the agent answers and tells is in <the sshd's folder>/answered.
#
# Once the agent listens the script says "agent <its process>", and runs until its
# standard input ends or it is told to end (SIGTERM): then it ends the agent and
# every process the agent started, and removes its folder and what it put into the
# sshd's.

set -u

sshd=${1:-}
program=${2:-}
runs=${3:-}

if [ ! -d "$sshd/home" ] || [ ! -x "$program" ] || { [ -n "$runs" ] && [ ! -x "$runs" ]; }; then
    echo "usage: test-agent.sh <the folder of a test-sshd.sh that runs> <a zutto-session built for this Mac> [<a program a session runs>]" >&2
    exit 64
fi

trap '' HUP INT

own=$(mktemp -d /tmp/zutto-a-XXXXXX) || exit 73
chmod 700 "$own"

cat > "$own/shell.sh" <<'SHELL'
#!/bin/sh
printf '\033]2;building\007'
printf '\033]7501;state=blocked:app=claude-code\007'
# With job control the program gets the terminal's foreground, as one a person started at a prompt has it.
set -m
sleep 86400
SHELL
chmod 755 "$own/shell.sh"

mkdir "$own/home"

HOME="$own/home" "$program" daemon --socket "$own/daemon-test" --catalog "$own/catalog" --agent 13 --holder-shell "${runs:-$own/shell.sh}" \
    < /dev/null > /dev/null 2>&1 &
agent=$!
asking=
follower=
reader=

# Every process below one, each named before what it started.
descendants() {
    local child

    for child in $(pgrep -P "$1"); do
        echo "$child"
        descendants "$child"
    done
}

end() {
    started=$(descendants $agent)
    kill $follower $asking $reader 2> /dev/null
    kill $agent 2> /dev/null
    sleep 0.3
    kill $started 2> /dev/null
    sleep 0.2
    kill -9 $agent $started 2> /dev/null
    wait $agent 2> /dev/null
    rm -f "$sshd/home/.local/bin/zutto-session" "$sshd/asked" "$sshd/answered"
    rm -rf "$own"
}

trap 'end; exit 0' TERM

tries=0

until [ -S "$own/agent" ]; do
    tries=$((tries + 1))

    if [ $tries -gt 1000 ] || ! kill -0 $agent 2> /dev/null; then
        echo "test-agent.sh: the agent does not listen on $own/agent" >&2
        end
        exit 69
    fi

    sleep 0.01
done

mkdir -p "$sshd/home/.local/bin"

cat > "$sshd/home/.local/bin/zutto-session" <<WORDS
#!/bin/sh
case "\$1" in
connect) exec "$program" connect --socket "$own/agent" --catalog "$own/catalog" ;;
*) exec "$program" "\$@" ;;
esac
WORDS
chmod 755 "$sshd/home/.local/bin/zutto-session"

# Another Zutto: it says hello, and then asks what is written into the file, line by
# line as it comes. What follows the file is a process of its own, which is ended by
# its number: the connection ends when its input does.
: > "$sshd/asked"
mkfifo "$own/asking"

( trap - HUP INT; exec tail -n +1 -f "$sshd/asked" ) > "$own/asking" &
follower=$!

(
    printf '%s\n' '{"ask":"hello","min_version":4,"version":4}'
    exec cat "$own/asking"
) | "$program" connect --socket "$own/agent" --catalog "$own/catalog" > "$sshd/answered" 2>&1 &
asking=$!

echo "agent $agent"

# The end of the input is waited for beside the script, so that being told to end is
# heard meanwhile.
cat <&0 > /dev/null &
reader=$!
wait $reader

end
exit 0
