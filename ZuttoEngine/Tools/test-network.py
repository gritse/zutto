#!/usr/bin/env python3
"""A network that fails when it is told to, between the app in the Simulator and an
sshd: for the UI tests, and for whoever tries by hand what the app does when the
connection goes.

    ZuttoEngine/Tools/test-network.py <folder> <port> <the sshd's port>
    ZuttoEngine/Tools/test-network.py <folder> <word>

The first form starts it: it listens on the port of 127.0.0.1, and hands on what comes
to the sshd (test-sshd.sh, or test-terminal.sh, which starts one), so a machine is added
in the app with 127.0.0.1 and this port. In place of the sshd's port it takes
<host>:<port>, for a machine elsewhere. The folder is made, and must not be there yet.

The second form, from another shell, tells the one that runs with that folder what the
network does from now on, and prints how it is then:

    pass         everything passes, as at the start
    freeze       every connection stays open and nothing passes, either way, as when the
                 phone has lost its network and does not know it yet
    slow <ms> [<bytes a second>]
                 each piece waits that long on its way, each way, and with a second
                 number no more than that passes in a second
    refuse       a new connection is refused, as on a machine whose sshd does not run;
                 those that are open stay, and pass
    cut          every open connection is reset, now, and nothing else changes: after
                 "pass" a new one is taken at once, after "refuse" it is refused
    state        changes nothing

So a machine that is switched off is "refuse" and then "cut", and one that is back is
"pass". The words can be typed into the terminal it runs in, too. It prints a line for
each word, and for each connection that comes and goes, with the time.

What was sent into a frozen network: after "pass" it arrives, as TCP sends it again,
unless the side that sent it has reset the connection meanwhile. Then it is thrown away
and the other side is reset, as nothing would send it any more. A connection that was
closed in order still delivers it, late, as a real one does: so a test sees whether the
app gives a silent connection up in the way that keeps old input from arriving.

"slow" is no measure of a real network: a piece waits until the one before it has gone on,
so many small pieces wait far longer than they would there. Take no times from it.

One thing differs from a network that is gone: a new connection into a frozen one is
made, by the Mac, and then hears nothing, where a real one would not be made.

For a test, which runs no program: the file "do" in the folder, moved there whole with a
word in it, is done and then removed, and "state" says how it is: the word, how many
connections are open, and how many were made since the start, as "freeze 1 3". A word it
does not know is answered in "state" with "unknown".

It runs until its standard input ends (Control-D) or it is told to end (SIGTERM,
Control-C), and then removes the folder. To leave it running without a terminal:

    tail -f /dev/null | ZuttoEngine/Tools/test-network.py /tmp/net 2301 2300 &
"""

import asyncio
import os
import shutil
import signal
import socket
import struct
import sys
import threading
import time

PIECE = 65536


class Network:
    def __init__(self, folder, port, server):
        self.folder = folder
        self.port = port
        self.server = server
        self.mode = "pass"
        self.delay = 0.0
        self.rate = 0
        self.open = set()
        self.carrying = {}
        self.made = 0
        self.listener = None
        self.accepting = None

    async def run(self):
        self.loop = asyncio.get_running_loop()
        self.passing = asyncio.Event()
        self.passing.set()
        self.ended = asyncio.Event()

        for number in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP):
            self.loop.add_signal_handler(number, self.ended.set)

        self.listen()
        self.say(f"127.0.0.1:{self.port} leads to {self.server[0]}:{self.server[1]}")
        self.write_state()
        threading.Thread(target=self.read_input, daemon=True).start()
        asking = asyncio.ensure_future(self.read_folder())

        await self.ended.wait()

        asking.cancel()
        self.stop_listening()
        await self.cut()

    # What it is told

    def read_input(self):
        for line in sys.stdin:
            asyncio.run_coroutine_threadsafe(self.do(line), self.loop).result()

        self.loop.call_soon_threadsafe(self.ended.set)

    async def read_folder(self):
        asked = os.path.join(self.folder, "do")

        while True:
            if os.path.exists(asked):
                with open(asked) as file:
                    known = await self.do(file.read())

                if not known:
                    self.write("state", "unknown\n")

                os.remove(asked)

            await asyncio.sleep(0.02)

    async def do(self, line):
        words = line.split()

        if not words:
            return True

        word, numbers = words[0], words[1:]

        if word == "slow" and 1 <= len(numbers) <= 2 and all(number.isdigit() for number in numbers):
            self.become("slow", int(numbers[0]) / 1000, int(numbers[1]) if len(numbers) > 1 else 0)
        elif word in ("pass", "freeze", "refuse") and not numbers:
            self.become(word)
        elif word == "cut" and not numbers:
            await self.cut()
        elif word != "state" or numbers:
            self.say(f"unknown: {line.strip()}")
            return False

        self.say(" ".join(words))
        self.write_state()

        return True

    def become(self, mode, delay=0.0, rate=0):
        self.mode, self.delay, self.rate = mode, delay, rate

        if mode == "freeze":
            self.passing.clear()
        else:
            self.passing.set()

        if mode == "refuse":
            self.stop_listening()
        else:
            self.listen()

    # Connections

    def listen(self):
        if self.listener:
            return

        self.listener = socket.socket()
        self.listener.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        self.listener.bind(("127.0.0.1", self.port))
        self.listener.listen(64)
        self.listener.setblocking(False)
        self.accepting = asyncio.ensure_future(self.accept(self.listener))

    def stop_listening(self):
        if self.listener:
            self.accepting.cancel()
            self.listener.close()
            self.listener = None

    async def accept(self, listener):
        while True:
            phone, _ = await self.loop.sock_accept(listener)
            self.made += 1
            number = self.made
            phone.setblocking(False)
            phone.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
            self.open.add(number)
            self.say(f"connection {number} came")
            self.write_state()
            self.carrying[number] = asyncio.ensure_future(self.carry(number, phone))

    async def carry(self, number, phone):
        machine = socket.socket()
        machine.setblocking(False)
        machine.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
        ways = []
        how = "closed"

        try:
            await self.passing.wait()
            await self.loop.sock_connect(machine, self.server)

            ways = [asyncio.ensure_future(self.hand_on(phone, machine)),
                    asyncio.ensure_future(self.hand_on(machine, phone))]
            await asyncio.gather(*ways)
        except OSError:
            # Reset by one side: so it is for the other.
            how = "reset"
            self.reset(phone, machine)
        except asyncio.CancelledError:
            how = "cut"
            self.reset(phone, machine)
        finally:
            for way in ways:
                way.cancel()

        # Closed once the ways let go of the sockets.
        await asyncio.gather(*ways, return_exceptions=True)
        phone.close()
        machine.close()
        self.open.discard(number)
        self.carrying.pop(number, None)
        self.say(f"connection {number} went: {how}")
        self.write_state()

    async def hand_on(self, source, target):
        """Until the source has no more to say, which the target is told then."""
        while True:
            try:
                data = await self.loop.sock_recv(source, PIECE)
            except OSError:
                # The other side hears of it when it could.
                await self.passing.wait()
                raise

            if self.delay:
                await asyncio.sleep(self.delay)

            if self.rate:
                await asyncio.sleep(len(data) / self.rate)

            if not self.passing.is_set():
                await self.passing.wait()

                # A side that reset the connection in the silence: what it sent before is lost with it.
                error = source.getsockopt(socket.SOL_SOCKET, socket.SO_ERROR)

                if error:
                    raise OSError(error, "reset while nothing passed")

            if not data:
                target.shutdown(socket.SHUT_WR)
                return

            await self.loop.sock_sendall(target, data)

    async def cut(self):
        carrying = list(self.carrying.values())

        for task in carrying:
            task.cancel()

        await asyncio.gather(*carrying, return_exceptions=True)

    def reset(self, *sockets):
        for each in sockets:
            try:
                # Closed without waiting, a connection is reset.
                each.setsockopt(socket.SOL_SOCKET, socket.SO_LINGER, struct.pack("ii", 1, 0))
            except OSError:
                # It is reset already, which a Mac answers so.
                pass

    # What it says

    def say(self, text):
        print(time.strftime("%H:%M:%S"), text, flush=True)

    def write_state(self):
        self.write("state", f"{self.mode} {len(self.open)} {self.made}\n")

    def write(self, name, text):
        path = os.path.join(self.folder, name)

        with open(path + ".new", "w") as file:
            file.write(text)

        os.replace(path + ".new", path)


def tell(folder, words):
    """Has the one that runs with the folder do something, and prints how it is then."""
    if not os.path.exists(os.path.join(folder, "state")):
        sys.exit(f"test-network.py: none runs with the folder {folder}")

    asked = os.path.join(folder, "do")

    with open(asked + ".new", "w") as file:
        file.write(" ".join(words) + "\n")

    os.replace(asked + ".new", asked)

    for _ in range(250):
        if not os.path.exists(asked):
            break

        time.sleep(0.02)
    else:
        sys.exit("test-network.py: no answer in five seconds")

    with open(os.path.join(folder, "state")) as file:
        state = file.read().split()

    if state == ["unknown"]:
        sys.exit("test-network.py: the words are pass, freeze, slow <ms> [<bytes a second>], refuse, cut and state")

    print(f"{state[0]}, {state[1]} open, {state[2]} made since the start")


def main():
    arguments = sys.argv[1:]

    if len(arguments) >= 2 and arguments[1].isalpha():
        tell(arguments[0], arguments[1:])
        return

    if len(arguments) != 3 or not arguments[1].isdigit() or not arguments[2].rpartition(":")[2].isdigit():
        sys.exit("usage: test-network.py <a folder that is not there yet> <port> [<host>:]<port of the sshd>\n"
                 "       test-network.py <the folder of one that runs> pass|freeze|slow <ms> [<bytes a second>]|refuse|cut|state")

    folder, port, server = arguments
    host, _, server_port = server.rpartition(":")

    # Looked up once, here: while it runs nothing may wait.
    address = socket.getaddrinfo(host or "127.0.0.1", int(server_port), socket.AF_INET, socket.SOCK_STREAM)[0][4]

    try:
        os.mkdir(folder, 0o700)
    except OSError as error:
        sys.exit(f"test-network.py: {folder}: {error.strerror}")

    try:
        asyncio.run(Network(folder, int(port), address).run())
    except OSError as error:
        sys.exit(f"test-network.py: {error}")
    finally:
        shutil.rmtree(folder, ignore_errors=True)


main()
