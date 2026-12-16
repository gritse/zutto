#!/usr/bin/env python3
"""Edits Zutto's appcast, the feed Sparkle reads to find a new version.

    appcast.py add <appcast.xml> --bundle-id ID --version 0.1.3 --build 5
        --minimum-system 27.0 --url URL --signature SIG --length N
        [--channel beta] [--phased SECONDS] [--notes FILE] [--date DATE]
    appcast.py remove <appcast.xml> --version 0.1.3
    appcast.py latest-stable <appcast.xml>

`add` puts the entry of a version into the feed, in place of the one with the same
version and the same build number, and makes the file when there is none. Without
--channel the entry is for everybody: that is also how a beta is promoted. With
--notes the file's text is the entry's description, as markdown; without, the entry
keeps the description of the one it replaces, and a new one has none. `remove` takes
the entry of a version out; one that is not there changes nothing. `latest-stable`
prints the version of the newest entry without a channel, or nothing.

Its rules:

- The entries are in one order by version and by build number alike: an entry whose
  marketing version is higher than another's has the higher build number, and no two
  have the same version or the same build number but for one entry given again.
  Sparkle compares the build number, so a release whose build number was not raised
  would be ignored for good. Such an entry is refused, and both are named.
- A feed has one bundle identifier, in `sparkle:bundleIdentifier`, which Sparkle checks
  against the app's: an entry of another is refused.
- The file is written the same way every time, the newest entry first, so that the
  diff of a rollout is its entry, and it is read back before it replaces the one there:
  notes with characters XML cannot carry are refused.

The feed's signature is not this script's: `rollout.py`, which imports it as a module,
signs the file afterwards with Sparkle's `sign_update`, which drops the signature there
was. Standard library alone, and Python 3.9 as Xcode's `/usr/bin/python3` is, so that it
runs, and is tested (`appcast_test.py`), anywhere.
"""

import argparse
import datetime
import email.utils
import os
import sys
import tempfile
import xml.etree.ElementTree as ET

SPARKLE = "http://www.andymatuschak.org/xml-namespaces/sparkle"

ET.register_namespace("sparkle", SPARKLE)

RELEASES = "https://github.com/gritse/zutto/releases"


class Refused(Exception):
    """What the feed cannot take, in words for whoever runs the rollout."""


def sparkle(name):
    return f"{{{SPARKLE}}}{name}"


def version_key(version):
    """A marketing version as numbers, to compare: 0.1.10 comes after 0.1.9."""

    parts = version.split(".")

    if not parts or not all(part.isdigit() for part in parts):
        raise Refused(f"{version!r} is not a version of numbers and dots")

    return tuple(int(part) for part in parts)


def build_number(text):
    if not text or not text.isdigit() or int(text) < 1:
        raise Refused(f"{text!r} is not a build number, a whole number from 1")

    return int(text)


def new_feed(bundle_id):
    rss = ET.Element("rss", {"version": "2.0"})
    channel = ET.SubElement(rss, "channel")

    ET.SubElement(channel, "title").text = "Zutto"
    ET.SubElement(channel, sparkle("bundleIdentifier")).text = bundle_id

    return rss


def read(path):
    """The feed in the file, or `None` when there is no file."""

    if not os.path.exists(path):
        return None

    try:
        return ET.parse(path).getroot()
    except ET.ParseError as error:
        raise Refused(f"{path} cannot be read as XML: {error}")


def channel_of(rss):
    channel = rss.find("channel")

    if rss.tag != "rss" or channel is None:
        raise Refused("the file is not an RSS feed with a channel")

    return channel


def entry_numbers(item):
    """The marketing version and the build number of an entry."""

    version = item.findtext(sparkle("shortVersionString"), "").strip()
    build = item.findtext(sparkle("version"), "").strip()

    return version, build


def check_bundle_id(channel, bundle_id):
    """Gives the feed the bundle identifier, or refuses another."""

    element = channel.find(sparkle("bundleIdentifier"))

    if element is None:
        element = ET.Element(sparkle("bundleIdentifier"))
        channel.insert(0, element)

    given = (element.text or "").strip()

    if given and given != bundle_id:
        raise Refused(f"the feed is for {given}, and this entry is for {bundle_id}")

    element.text = bundle_id


def check_order(items, version, build):
    """Refuses an entry that is out of order with one of the others."""

    key = version_key(version)
    number = build_number(build)

    for item in items:
        other_version, other_build = entry_numbers(item)
        other_key = version_key(other_version)
        other_number = build_number(other_build)

        if key == other_key or number == other_number:
            raise Refused(
                f"{version} (build {build}) has the version or the build number of {other_version} "
                f"(build {other_build}) already in the feed: every release has a version and a build number of its own"
            )

        if (key > other_key) != (number > other_number):
            raise Refused(
                f"{version} (build {build}) is out of order with {other_version} (build {other_build}) "
                "already in the feed: a higher version needs a higher build number"
            )


def make_item(args, version, build, replaced):
    """The entry. Without --notes it keeps the description of the entry it replaces,
    so that a beta promoted to stable keeps its notes."""

    item = ET.Element("item")

    ET.SubElement(item, "title").text = f"Zutto {version}"
    ET.SubElement(item, "link").text = f"{RELEASES}/tag/v{version}"
    ET.SubElement(item, sparkle("version")).text = build
    ET.SubElement(item, sparkle("shortVersionString")).text = version
    ET.SubElement(item, sparkle("minimumSystemVersion")).text = args.minimum_system

    if args.channel:
        ET.SubElement(item, sparkle("channel")).text = args.channel

    if args.phased is not None:
        ET.SubElement(item, sparkle("phasedRolloutInterval")).text = str(args.phased)

    ET.SubElement(item, sparkle("fullReleaseNotesLink")).text = RELEASES

    if args.notes:
        with open(args.notes, encoding="utf-8") as file:
            notes = file.read().strip()

        if notes:
            ET.SubElement(item, "description", {sparkle("format"): "markdown"}).text = notes
    elif replaced is not None and replaced.find("description") is not None:
        item.append(replaced.find("description"))

    ET.SubElement(item, "pubDate").text = args.date or email.utils.format_datetime(datetime.datetime.now(datetime.timezone.utc))
    ET.SubElement(item, "enclosure", {
        "url": args.url,
        sparkle("edSignature"): args.signature,
        "length": str(args.length),
        "type": "application/octet-stream",
    })

    return item


def add(args):
    version = args.version.removeprefix("v")
    build = args.build

    version_key(version)
    build_number(build)

    if args.channel and args.channel != "beta":
        raise Refused(f"{args.channel!r} is not a channel Zutto reads: beta, or none for stable")

    if args.phased is not None and args.phased < 1:
        raise Refused("--phased takes a number of seconds from 1")

    rss = read(args.appcast)

    if rss is None:
        rss = new_feed(args.bundle_id)

    channel = channel_of(rss)

    check_bundle_id(channel, args.bundle_id)

    items = channel.findall("item")
    replaced = next((item for item in items if entry_numbers(item) == (version, build)), None)
    others = [item for item in items if item is not replaced]

    check_order(others, version, build)

    for item in items:
        channel.remove(item)

    write(args.appcast, rss, channel, others + [make_item(args, version, build, replaced)])


def remove(args):
    version = args.version.removeprefix("v")
    rss = read(args.appcast)

    if rss is None:
        print(f"There is no {args.appcast}: nothing changed.")

        return

    channel = channel_of(rss)
    items = channel.findall("item")
    kept = [item for item in items if entry_numbers(item)[0] != version]

    if len(kept) == len(items):
        print(f"Zutto {version} is not in the feed: nothing changed.")

        return

    for item in items:
        channel.remove(item)

    write(args.appcast, rss, channel, kept)


def latest_stable_version(path):
    """The version of the newest entry without a channel, or `None`."""

    rss = read(path)

    if rss is None:
        return None

    stable = [item for item in channel_of(rss).findall("item") if item.find(sparkle("channel")) is None]

    if not stable:
        return None

    newest = max(stable, key=lambda item: build_number(entry_numbers(item)[1]))

    return entry_numbers(newest)[0]


def latest_stable(args):
    version = latest_stable_version(args.appcast)

    if version is not None:
        print(version)


def write(path, rss, channel, items):
    """Writes the feed with its entries newest first, laid out the same every time."""

    items.sort(key=lambda item: build_number(entry_numbers(item)[1]), reverse=True)

    for item in items:
        channel.append(item)

    ET.indent(rss, space="  ")

    text = '<?xml version="1.0" encoding="utf-8"?>\n' + ET.tostring(rss, encoding="unicode") + "\n"

    try:
        ET.fromstring(text.encode("utf-8"))
    except ET.ParseError as error:
        raise Refused(f"the feed would not be well-formed XML ({error}): the notes have characters XML cannot carry")

    folder = os.path.dirname(os.path.abspath(path))

    with tempfile.NamedTemporaryFile("w", encoding="utf-8", dir=folder, delete=False) as file:
        file.write(text)

    os.replace(file.name, path)


def parser():
    main = argparse.ArgumentParser(description="Edits Zutto's appcast.")
    commands = main.add_subparsers(dest="command", required=True)

    adding = commands.add_parser("add", help="put the entry of a version into the feed")
    adding.add_argument("appcast")
    adding.add_argument("--bundle-id", required=True)
    adding.add_argument("--version", required=True)
    adding.add_argument("--build", required=True)
    adding.add_argument("--minimum-system", required=True)
    adding.add_argument("--url", required=True)
    adding.add_argument("--signature", required=True)
    adding.add_argument("--length", required=True, type=int)
    adding.add_argument("--channel")
    adding.add_argument("--phased", type=int)
    adding.add_argument("--notes")
    adding.add_argument("--date")
    adding.set_defaults(run=add)

    removing = commands.add_parser("remove", help="take the entry of a version out of the feed")
    removing.add_argument("appcast")
    removing.add_argument("--version", required=True)
    removing.set_defaults(run=remove)

    newest = commands.add_parser("latest-stable", help="print the version of the newest entry without a channel")
    newest.add_argument("appcast")
    newest.set_defaults(run=latest_stable)

    return main


def main(argv=None):
    args = parser().parse_args(argv)

    try:
        args.run(args)
    except Refused as refusal:
        print(f"appcast.py: {refusal}", file=sys.stderr)

        return 1

    return 0


if __name__ == "__main__":
    sys.exit(main())
