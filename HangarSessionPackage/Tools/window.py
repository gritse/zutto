#!/usr/bin/env python3
"""Plays a Hangar window by hand, for trying hangar-session on a machine.

It runs `hangar-session connect <session>` on the machine, through ssh as Hangar will
(`ssh -T <destination> hangar-session connect <session>`), or here with --local, says
hello, and then does what it is told on its own standard input, one command a line:

    resize [cols rows]     the window's terminal has this size (80 24)
    start [program]        start the program where a shell would be, as its own name;
                           without one, the shell the session chooses there: the
                           account's, as a login shell, in the home folder
    type <text>            bytes for the shell; \\r \\n \\t \\e \\xNN are read
    attach                 a fresh terminal shows the tab from here on: asks for a paint
    detach                 the tab has no terminal from here on
    terminate              end the shell and what runs in it
    close                  let go of the session, as a window that closes its tab
    go                     leave without a word, as an app that quits or crashes
    wait <seconds>         do nothing for a while

When the commands end it leaves without a word. Every frame that arrives is printed:
a message as its JSON, data as a count and what it looks like. Each piece of the
shell's output is answered with its credit, without which a session stops sending.

The protocol is in docs/server-research.md, section 12.4.
"""

import argparse
import json
import re
import struct
import subprocess
import sys
import threading
import time

CONTROL, SHELL, PAINT, APP_TEXT = 0, 1, 2, 3
DATA, CREDIT, CLOSE = 0, 1, 2

ESCAPES = re.compile(rb"\x1b\][^\x07\x1b]*(\x07|\x1b\\)|\x1b\[[0-9;?<=>]*[ -/]*[@-~]|\x1b[()][0-9A-B]|\x1b[=>78]")


def frame(channel, kind, payload=b""):
    return struct.pack("<IBI", channel, kind, len(payload)) + payload


def message(type_, **body):
    return frame(CONTROL, DATA, json.dumps({"type": type_, **body}, sort_keys=True, separators=(",", ":")).encode())


def say(line):
    print(line, flush=True)


def preview(payload, limit):
    text = ESCAPES.sub(b"", payload).decode("utf-8", "replace")
    shown = repr(text[:limit])

    return shown + (" …" if len(text) > limit else "")


class Window:
    def __init__(self, command, options):
        self.options = options
        self.program = subprocess.Popen(command, stdin=subprocess.PIPE, stdout=subprocess.PIPE, bufsize=0)
        self.ended = threading.Event()
        self.reader = threading.Thread(target=self.read, daemon=True)
        self.reader.start()

    def send(self, data):
        try:
            self.program.stdin.write(data)
            self.program.stdin.flush()
        except (BrokenPipeError, ValueError):
            say("! the connection is gone, and nothing was sent")

    def read_exactly(self, count):
        data = b""

        while len(data) < count:
            piece = self.program.stdout.read(count - len(data))

            if not piece:
                return None

            data += piece

        return data

    def read(self):
        while True:
            header = self.read_exactly(9)

            if header is None:
                break

            channel, kind, length = struct.unpack("<IBI", header)
            payload = self.read_exactly(length)

            if payload is None:
                say("! the connection ended in the middle of a frame")
                break

            self.show(channel, kind, payload)

        self.ended.set()

    def show(self, channel, kind, payload):
        limit = self.options.preview

        if channel == CONTROL and kind == DATA:
            say("< " + payload.decode("utf-8", "replace"))
        elif channel == CONTROL and kind == CLOSE:
            say("< CLOSE " + payload.decode("utf-8", "replace"))
        elif channel == SHELL and kind == DATA:
            say(f"< output, {len(payload)} bytes: {preview(payload, limit)}")
            self.send(frame(SHELL, CREDIT, struct.pack("<I", len(payload))))
        elif channel == PAINT and kind == DATA:
            say(f"< paint, {len(payload)} bytes: {preview(payload, self.options.paint)}")
        elif channel == APP_TEXT and kind == DATA:
            say(f"< the app's text, {len(payload)} bytes: {preview(payload, limit)}")
        else:
            say(f"< channel {channel}, kind {kind}, {len(payload)} bytes (not known here)")

    def hello(self):
        features = ["paint-1", "host-shell-1"]
        hello = {"emulator": self.options.emulator, "features": features, "min_version": 1, "version": 1}

        self.send(message("hello", hello=hello))

    def do(self, line):
        """Carries out one command. Returns False when the window is to end."""
        command, _, rest = line.strip().partition(" ")
        options = self.options

        if not command or command.startswith("#"):
            return True

        say("> " + line.strip())

        if command == "resize":
            cols, rows = (int(word) for word in rest.split()) if rest else (80, 24)
            size = {"cell_height": 16, "cell_width": 8, "cols": cols, "rows": rows}

            self.send(message("resize", size=size))
        elif command == "start" and rest:
            start = {
                "directory": options.directory,
                "environment": options.environment,
                "executable": rest,
                "name": rest.rsplit("/", 1)[-1],
            }

            self.send(message("start", start=start))
        elif command == "start":
            # What a window on another machine says: only what its terminal is to a
            # program. A session that does not name host-shell-1 in its hello cannot
            # read this, and ends the connection.
            self.send(message("start", start={"terminal_environment": options.terminal}))
        elif command == "type":
            typed = rest.replace("\\e", "\\x1b").encode().decode("unicode_escape").encode("latin-1")

            self.send(frame(SHELL, DATA, typed))
        elif command in ("attach", "detach", "terminate"):
            self.send(message(command))
        elif command == "close":
            self.send(frame(CONTROL, CLOSE))
            self.program.stdin.close()
            self.ended.wait(10)

            return False
        elif command == "go":
            return False
        elif command == "wait":
            self.ended.wait(float(rest))
        else:
            say(f"! {command} is no command")

        return not self.ended.is_set()

    def leave(self):
        """Ends the program that carries the connection, and says how it ended."""
        if self.program.poll() is None and not self.ended.is_set():
            self.program.kill()

        status = self.program.wait()

        self.reader.join(2)
        say(f"= the connection ended, and its program exited with {status}")

        return status


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)

    parser.add_argument("destination", help="what ssh connects to, or with --local the path of hangar-session here")
    parser.add_argument("session", help="the session's name, or the absolute path of its socket")
    parser.add_argument("--local", action="store_true", help="run hangar-session here, without ssh")
    parser.add_argument("--directory", default="/", help="where a named program starts")
    parser.add_argument("--env", action="append", default=[], metavar="NAME=value", help="a variable a named program starts with")
    parser.add_argument("--term", action="append", default=[], metavar="NAME=value", help="what the terminal is to the shell the session chooses")
    parser.add_argument("--emulator", default="window.py", help="what the window says its emulator is")
    parser.add_argument("--preview", type=int, default=160, help="how many characters of output are shown")
    parser.add_argument("--paint", type=int, default=160, help="how many characters of a paint are shown")

    options = parser.parse_args()
    options.environment = options.env or ["TERM=xterm-256color", "LANG=C.UTF-8", "PATH=/usr/local/bin:/usr/bin:/bin"]
    options.terminal = options.term or ["TERM=xterm-256color", "COLORTERM=truecolor", "TERM_PROGRAM=Hangar"]

    if options.local:
        command = [options.destination, "connect", options.session]
    else:
        command = ["ssh", "-T", options.destination, "hangar-session", "connect", options.session]

    window = Window(command, options)
    window.hello()

    for line in sys.stdin:
        if not window.do(line):
            break

        # A moment for what the command brought back to be printed in its place.
        time.sleep(0.05)

    return window.leave()


if __name__ == "__main__":
    sys.exit(main())
