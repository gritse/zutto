#!/usr/bin/python3 -I
"""Offers a release of Zutto to the Zuttos that are installed: puts its entry into the
appcast that Sparkle reads (https://gritse.github.io/zutto/appcast.xml), signed with
the key that signs updates, and sets the GitHub release's flags to match.

  Scripts/rollout.py <tag> <stable|beta|remove> [--phased <seconds>] [--notes <file.md>] [--dry-run] [--yes]

  stable   the entry without a channel, for every Zutto; also how a beta is promoted.
           The release becomes a full release and the latest one.
  beta     the entry in the beta channel, for a Zutto with auto-update-channel = beta.
           The release stays a prerelease, as release.yml publishes every release.
  remove   takes the version's entry out. Whoever updated to it keeps it; the others
           are offered the newest entry left. The release is left as it is.

  --phased <seconds>  offers the entry to one seventh more of the Zuttos each interval
                      (Sparkle's phased rollout; a check by hand always finds it)
  --notes <file.md>   markdown shown in the update window, and put above the build's
                      text in the GitHub release's notes. An entry rolled out without
                      it has no notes in the window, so give it again when promoting.
  --dry-run           every check, the entry and the diff; nothing is published
  --yes               no question before publishing

It runs on the maintainer's Mac, with Xcode's /usr/bin/python3 (3.9) and its standard
library alone, and imports appcast.py beside it. The Mac's login Keychain has the
private key, account `zutto` (made once with Sparkle's `generate_keys --account zutto`;
its public half is ZUTTO_UPDATE_PUBLIC_KEY of the Release configuration in
project.xcproj). In order, stopping at the first thing that is wrong, it:

  1. finds Sparkle's sign_update and generate_keys (SPARKLE_BIN, else the newest
     SourcePackages/artifacts/sparkle/Sparkle/bin in Zutto's DerivedData), gh, git
  2. downloads Zutto-<version>.zip from the GitHub release <tag>
  3. verifies its build attestation: made by release.yml, from the tag
  4. unpacks it and checks the app's code signature, the team, Gatekeeper and the
     stapled ticket
  5. reads the version (the tag's), the build number, the least macOS, the bundle
     identifier, the feed (the one written here) and the public key (the Keychain's)
     from its Info.plist
  6. signs the zip
  7. brings the gh-pages checkout to origin's gh-pages: ZUTTO_PAGES, by default
     ~/Library/Caches/zutto-rollout/gh-pages, cloned from ZUTTO_PAGES_REMOTE, by
     default this repository's origin, when it is not there. It is a cache: whatever
     it has that origin does not, as a commit of a run that failed, is thrown away
  8. puts the entry into appcast.xml with appcast.py, which refuses a build number that
     is out of order with the entries there
  9. signs the appcast, and verifies the signature
 10. shows what changed, and asks
 11. commits it, signed, to gh-pages, pushes it to origin (the mirror carries it to
     GitHub, whose Pages serve it within about ten minutes), and then sets the
     release's flags and notes: stable makes it a full release, the latest one when it
     is the newest stable entry of the feed and not the latest otherwise. A commit or a
     push that fails leaves the checkout as origin has it, and the release as it was; a
     push that says it failed is checked against origin first, which may have taken it.
     A release that cannot be edited after the push is said, and the same command run
     again sets it (restarting a phased entry's clock), or it is set on GitHub by hand.
     Interrupted before the commit, nothing was published; after, the next run shows
     what origin has.

`remove` runs steps 1 and 7 to 11, without touching the release.

Every program it runs goes through a `Runner`, as an argument list and never through a
shell; its tests (`rollout_test.py`) hand it a fake one.

gh-pages lives on origin, beside main, and is made once, by hand, before the first
rollout, in a clone of this repository:

  git switch --orphan gh-pages
  touch .nojekyll
  git add .nojekyll
  git commit -S -m "Start the pages that serve the appcast"
  git push origin gh-pages
  git switch main

then on GitHub, once the mirror has it: Settings, Pages, "Deploy from a branch",
gh-pages, / (root).

  Scripts/rollout.py --test <folder> --key-file <file> [--url <base>] <tag> <stable|beta|remove> [...]

writes the feed a Debug build reads, for trying an update by hand: the zip is
<folder>/Zutto-<version>.zip, already there, and only its code signature is checked;
the key is the private key in <file> (a base64 Ed25519 seed, as Sparkle's tools take
it) and the Keychain is never read; the feed is <folder>/appcast.xml; the zip's URL is
<base>/Zutto-<version>.zip, by default http://127.0.0.1:8377, where the folder is
served (python3 -m http.server 8377 --bind 127.0.0.1 --directory <folder>). Neither gh
nor git is run. The build's own feed must be <base>/appcast.xml, which keeps a test
rollout from ever carrying a release build.
"""

import argparse
import difflib
import glob
import os
import plistlib
import re
import shutil
import subprocess
import sys
import tempfile
import xml.parsers.expat

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import appcast  # noqa: E402

REPO = "gritse/zutto"
FEED = "https://gritse.github.io/zutto/appcast.xml"
TEAM = "2QN8MRJ9Q8"
ACCOUNT = "zutto"
TEST_BASE = "http://127.0.0.1:8377"
REPOSITORY = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SPARKLE_IN_DERIVED_DATA = "Library/Developer/Xcode/DerivedData/Zutto-*/SourcePackages/artifacts/sparkle/Sparkle/bin"

USAGE = (
    "usage: rollout.py [--test <folder> --key-file <file> [--url <base>]] <tag> <stable|beta|remove> "
    "[--phased <seconds>] [--notes <file.md>] [--dry-run] [--yes]"
)

BUILT_FROM = "Built from "


class Failure(Exception):
    """What stops the rollout, in words for whoever runs it."""


class Result:
    """How a program ended, with what it printed when that was asked for."""

    def __init__(self, status, out="", err=""):
        self.status = status
        self.out = out
        self.err = err


class Runner:
    """The world outside the script: the programs it runs, each as a list of arguments,
    and the question it asks. Tests hand the rollout a fake in its place."""

    def run(self, argv, capture=False):
        """Runs a program. Its output goes to the terminal, or is handed back with
        `capture`."""

        sys.stdout.flush()

        try:
            if capture:
                done = subprocess.run(argv, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
            else:
                done = subprocess.run(argv)
        except OSError as error:
            return Result(127, "", f"{argv[0]}: {error.strerror}\n")

        return Result(done.returncode, done.stdout or "", done.stderr or "")

    def which(self, name):
        return shutil.which(name)

    def ask(self, question):
        try:
            return input(question)
        except EOFError:
            return ""


class Options:
    """The command line."""

    def __init__(self):
        self.test_folder = None
        self.key_file = None
        self.base = TEST_BASE
        self.phased = None
        self.notes = None
        self.dry_run = False
        self.yes = False
        self.tag = None
        self.what = None

    @property
    def version(self):
        return self.tag[1:]

    @property
    def zip_name(self):
        return f"Zutto-{self.version}.zip"


def parse(argv):
    options = Options()
    valued = {"--test": "test_folder", "--key-file": "key_file", "--url": "base", "--phased": "phased", "--notes": "notes"}
    positional = []
    index = 0

    while index < len(argv):
        argument = argv[index]

        if argument in valued:
            if index + 1 == len(argv) or not argv[index + 1]:
                raise Failure(USAGE)

            setattr(options, valued[argument], argv[index + 1])
            index += 2
        elif argument == "--dry-run":
            options.dry_run = True
            index += 1
        elif argument == "--yes":
            options.yes = True
            index += 1
        elif argument.startswith("-"):
            raise Failure(USAGE)
        else:
            positional.append(argument)
            index += 1

    if len(positional) != 2:
        raise Failure(USAGE)

    options.tag, options.what = positional

    if not options.tag.startswith("v") or len(options.tag) == 1:
        raise Failure(f"the tag is v<version>, as v0.1.3: {options.tag}")

    if options.what not in ("stable", "beta", "remove"):
        raise Failure(USAGE)

    if options.what == "remove" and (options.phased is not None or options.notes is not None):
        raise Failure("remove takes neither --phased nor --notes")

    if options.phased is not None and not options.phased.isdigit():
        raise Failure(f"--phased takes a number of seconds: {options.phased}")

    return options


def merge_notes(notes, body):
    """The release's notes: the given ones above the build's text that release.yml wrote,
    which begins with "Built from", with a blank line between, so that a second rollout
    with notes replaces the first. A body without that text is kept whole below them."""

    lines = body.splitlines(keepends=True)
    start = next((index for index, line in enumerate(lines) if line.startswith(BUILT_FROM)), None)
    below = body if start is None else "".join(lines[start:])

    return notes.rstrip() + "\n\n" + below.lstrip("\n")


def same_file(first, second):
    with open(first, "rb") as one, open(second, "rb") as other:
        return one.read() == other.read()


class Rollout:
    def __init__(self, options, runner, environment):
        self.options = options
        self.runner = runner
        self.environment = environment
        self.home = environment.get("HOME") or os.path.expanduser("~")
        self.feed = FEED
        self.keys = ["--account", ACCOUNT]
        self.sparkle = None
        self.pages = None
        self.work = None
        self.stage = "before"

    @property
    def testing(self):
        return self.options.test_folder is not None

    # Running

    def step(self, argv, failure):
        """Runs a program whose output goes to the terminal, and stops with `failure`
        when it fails."""

        if self.runner.run(argv).status != 0:
            raise Failure(failure)

    def output(self, argv, failure):
        """Runs a program for what it prints, and stops with `failure` when it fails."""

        result = self.runner.run(argv, capture=True)

        if result.status != 0:
            sys.stderr.write(result.err)

            raise Failure(failure)

        return result.out

    def git(self, *arguments):
        return ["git", "-C", self.pages] + list(arguments)

    def sign_update(self, *arguments):
        return [os.path.join(self.sparkle, "sign_update")] + self.keys + list(arguments)

    # The steps

    def run(self):
        self.check_options()
        self.find_tools()

        with tempfile.TemporaryDirectory() as work:
            self.work = work
            entry = None

            if self.options.what != "remove":
                entry = self.check_release()

            current = self.bring_feed()
            candidate = self.edit_feed(current, entry)

            if candidate is None:
                print("Nothing to roll out.")

                return

            self.sign_feed(candidate)
            self.show(current, candidate)

            if self.options.dry_run:
                print("Dry run: nothing was published.")

                return

            self.confirm()

            if self.testing:
                try:
                    shutil.copyfile(candidate, current)
                except OSError as error:
                    raise Failure(f"the feed cannot be written to {current}: {error.strerror}")

                print(f"The feed in {self.options.test_folder} has Zutto {self.options.version} ({self.options.what}).")

                return

            self.publish(current, candidate)

    def check_options(self):
        options = self.options

        if options.notes is not None:
            if not os.path.isfile(options.notes):
                raise Failure(f"no notes at {options.notes}")

            options.notes = os.path.abspath(options.notes)

            try:
                with open(options.notes, encoding="utf-8") as file:
                    file.read()
            except UnicodeDecodeError:
                raise Failure(f"the notes at {options.notes} are not UTF-8 text")
            except OSError as error:
                raise Failure(f"the notes at {options.notes} cannot be read: {error.strerror}")

        if self.testing:
            if not os.path.isdir(options.test_folder):
                raise Failure(f"no folder at {options.test_folder}")

            if options.key_file is None:
                raise Failure("--test needs --key-file")

            if not os.path.isfile(options.key_file):
                raise Failure(f"no key file at {options.key_file}")

            options.test_folder = os.path.abspath(options.test_folder)
            options.base = options.base[:-1] if options.base.endswith("/") else options.base
            self.feed = f"{options.base}/appcast.xml"
            self.keys = ["--ed-key-file", os.path.abspath(options.key_file)]
        elif options.key_file is not None:
            raise Failure("--key-file is for --test alone: a release is signed with the Keychain's key")

    def find_tools(self):
        """1. Sparkle's tools, gh and git."""

        sparkle = self.environment.get("SPARKLE_BIN")
        named_by = "SPARKLE_BIN"

        if not sparkle:
            found = sorted(glob.glob(os.path.join(self.home, SPARKLE_IN_DERIVED_DATA)), key=os.path.getmtime, reverse=True)

            if not found:
                raise Failure(
                    "Sparkle's tools are not found in Zutto's DerivedData: build Zutto in Xcode once, "
                    "or set SPARKLE_BIN to Sparkle's bin folder"
                )

            sparkle = found[0]
            named_by = "Zutto's DerivedData"

        for tool in ("sign_update", "generate_keys"):
            path = os.path.join(sparkle, tool)

            if not (os.path.isfile(path) and os.access(path, os.X_OK)):
                raise Failure(f"there is no {tool} in {sparkle}, which {named_by} names")

        self.sparkle = sparkle

        if not self.testing:
            for tool in ("gh", "git"):
                if self.runner.which(tool) is None:
                    raise Failure(f"{tool} is needed")

    def check_release(self):
        """2. to 6. The archive, where it came from, the app in it, and its signature."""

        options = self.options
        archive = os.path.join(self.work, options.zip_name)

        if self.testing:
            source = os.path.join(options.test_folder, options.zip_name)

            if not os.path.isfile(source):
                raise Failure(f"no {options.zip_name} in {options.test_folder}")

            shutil.copyfile(source, archive)
        else:
            self.step(
                ["gh", "release", "download", options.tag, "-R", REPO, "-p", options.zip_name, "-D", self.work],
                f"{options.zip_name} cannot be downloaded from the release {options.tag}",
            )

            if not os.path.isfile(archive):
                raise Failure(f"the release {options.tag} has no {options.zip_name}")

            self.step(
                [
                    "gh", "attestation", "verify", archive,
                    "--repo", REPO,
                    "--signer-workflow", f"{REPO}/.github/workflows/release.yml",
                    "--source-ref", f"refs/tags/{options.tag}",
                ],
                f"{options.zip_name} has no attestation that release.yml built it from {options.tag}",
            )

        app = self.check_app(archive)
        info = self.check_info(app)
        signature = self.output(self.sign_update("-p", archive), f"{options.zip_name} cannot be signed").strip()

        if self.testing:
            url = f"{options.base}/{options.zip_name}"
        else:
            url = f"https://github.com/{REPO}/releases/download/{options.tag}/{options.zip_name}"

        return {
            "bundle_id": info["CFBundleIdentifier"],
            "build": info["CFBundleVersion"],
            "minimum_system": info["LSMinimumSystemVersion"],
            "url": url,
            "signature": signature,
            "length": os.path.getsize(archive),
        }

    def check_app(self, archive):
        """4. The app's signature, its team, Gatekeeper and its ticket."""

        unpacked = os.path.join(self.work, "unpacked")
        app = os.path.join(unpacked, "Zutto.app")

        os.mkdir(unpacked)
        self.step(["ditto", "-x", "-k", archive, unpacked], f"{self.options.zip_name} cannot be unpacked")

        if not os.path.isdir(app):
            raise Failure(f"{self.options.zip_name} has no Zutto.app at its top")

        self.step(["codesign", "--verify", "--deep", "--strict", app], "the app's code signature is not valid")

        if not self.testing:
            described = self.runner.run(["codesign", "-dv", app], capture=True)
            team = re.search(r"^TeamIdentifier=(.*)$", described.err, re.MULTILINE)
            signed_by = team.group(1).strip() if team else ""

            if signed_by != TEAM:
                raise Failure(f"the app is signed by team '{signed_by}', not {TEAM}")

            self.step(["spctl", "--assess", "--type", "execute", app], "Gatekeeper refuses the app")
            self.step(["xcrun", "stapler", "validate", app], "the app has no valid notarization ticket")

        return app

    def check_info(self, app):
        """5. What the app says of itself."""

        options = self.options
        path = os.path.join(app, "Contents", "Info.plist")

        try:
            with open(path, "rb") as file:
                plist = plistlib.load(file)
        except (OSError, ValueError, xml.parsers.expat.ExpatError) as error:
            raise Failure(f"the app's Info.plist cannot be read: {error}")

        info = {}

        for key in ("CFBundleShortVersionString", "CFBundleVersion", "LSMinimumSystemVersion", "CFBundleIdentifier", "SUFeedURL", "SUPublicEDKey"):
            if key not in plist:
                raise Failure(f"the app's Info.plist has no {key}")

            info[key] = str(plist[key])

        if info["CFBundleShortVersionString"] != options.version:
            raise Failure(f"the app is version {info['CFBundleShortVersionString']}, the tag {options.tag}")

        if not re.fullmatch(r"[1-9][0-9]*", info["CFBundleVersion"]):
            raise Failure(f"the app's build number is not a whole number: {info['CFBundleVersion']}")

        if info["SUFeedURL"] != self.feed:
            raise Failure(
                f"the app reads its updates from {info['SUFeedURL']}, and this writes {self.feed}: "
                "it could never be updated through this feed"
            )

        if not self.testing:
            keychain_key = self.output(
                [os.path.join(self.sparkle, "generate_keys"), "--account", ACCOUNT, "-p"],
                f"the Keychain has no key that signs updates, account {ACCOUNT}",
            ).strip()

            if info["SUPublicEDKey"] != keychain_key:
                raise Failure(
                    f"the app's public key is {info['SUPublicEDKey']}, and the Keychain's is {keychain_key}: "
                    "the app could not be updated from with this key"
                )

        return info

    def bring_feed(self):
        """7. Where the feed is: the test folder's, or the gh-pages checkout's, brought to
        origin's. The checkout is a cache of origin's branch: what a run that failed left
        there is never published by the next one without being in its diff."""

        if self.testing:
            return os.path.join(self.options.test_folder, "appcast.xml")

        self.pages = os.path.abspath(
            self.environment.get("ZUTTO_PAGES") or os.path.join(self.home, "Library/Caches/zutto-rollout/gh-pages")
        )
        remote = self.environment.get("ZUTTO_PAGES_REMOTE") or self.output(
            ["git", "-C", REPOSITORY, "remote", "get-url", "origin"],
            f"{REPOSITORY} has no origin to take gh-pages from",
        ).strip()

        if not os.path.isdir(os.path.join(self.pages, ".git")):
            os.makedirs(os.path.dirname(self.pages), exist_ok=True)
            self.step(
                ["git", "clone", "--branch", "gh-pages", "--single-branch", remote, self.pages],
                f"gh-pages cannot be cloned from {remote}: make it once, as the top of this script says",
            )

        self.step(self.git("fetch", "--quiet", "origin", "gh-pages"), f"origin's gh-pages cannot be fetched into {self.pages}")

        head = self.runner.run(self.git("rev-parse", "HEAD"), capture=True)
        origin = self.output(self.git("rev-parse", "origin/gh-pages"), f"{self.pages} has no origin/gh-pages")
        status = self.output(self.git("status", "--porcelain"), f"git cannot tell what {self.pages} has")

        if head.status != 0 or head.out.strip() != origin.strip() or status.strip():
            print(f"{self.pages} had what origin's gh-pages does not: it is set back to origin's.")

        self.step(
            self.git("checkout", "--quiet", "--force", "-B", "gh-pages", "origin/gh-pages"),
            f"{self.pages} cannot be set to origin's gh-pages",
        )
        self.step(self.git("clean", "--quiet", "-fdx"), f"{self.pages} cannot be cleaned")

        return os.path.join(self.pages, "appcast.xml")

    def edit_feed(self, current, entry):
        """8. The entry, in a copy of the feed. `None` when that changes nothing."""

        options = self.options
        candidate = os.path.join(self.work, "appcast.xml")

        if os.path.isfile(current):
            shutil.copyfile(current, candidate)

        try:
            if options.what == "remove":
                appcast.remove(argparse.Namespace(appcast=candidate, version=options.version))
            else:
                appcast.add(argparse.Namespace(
                    appcast=candidate,
                    bundle_id=entry["bundle_id"],
                    version=options.version,
                    build=entry["build"],
                    minimum_system=entry["minimum_system"],
                    url=entry["url"],
                    signature=entry["signature"],
                    length=entry["length"],
                    channel="beta" if options.what == "beta" else None,
                    phased=None if options.phased is None else int(options.phased),
                    notes=options.notes,
                    date=None,
                ))
        except appcast.Refused as refusal:
            raise Failure(f"the appcast refuses it: {refusal}")

        if not os.path.isfile(candidate) or (os.path.isfile(current) and same_file(current, candidate)):
            return None

        return candidate

    def sign_feed(self, candidate):
        """9. The feed's signature."""

        self.step(self.sign_update(candidate), "the appcast cannot be signed")
        self.step(self.sign_update("--verify", candidate), "the appcast's signature does not verify")

    def show(self, current, candidate):
        """10. What changes."""

        before = []

        if os.path.isfile(current):
            with open(current, encoding="utf-8") as file:
                before = file.read().splitlines(keepends=True)

        with open(candidate, encoding="utf-8") as file:
            after = file.read().splitlines(keepends=True)

        label = current if os.path.isfile(current) else "/dev/null"

        for line in difflib.unified_diff(before, after, fromfile=label, tofile=candidate):
            sys.stdout.write(line if line.endswith("\n") else line + "\n")

    def confirm(self):
        if self.options.yes:
            return

        answer = self.runner.ask(f"Roll out Zutto {self.options.version} ({self.options.what})? [y/N] ")

        if answer.strip() not in ("y", "Y"):
            raise Failure("nothing was published")

    def publish(self, current, candidate):
        """11. The commit, the push, and then the release."""

        options = self.options
        release_notes = self.release_notes()
        latest = options.what == "stable" and appcast.latest_stable_version(candidate) == options.version
        message = {
            "stable": f"Roll out Zutto {options.version}",
            "beta": f"Roll out Zutto {options.version} to beta",
            "remove": f"Take Zutto {options.version} out of the appcast",
        }[options.what]

        shutil.copyfile(candidate, current)

        with open(os.path.join(self.pages, ".nojekyll"), "a"):
            pass

        self.stage = "publishing"

        for argv, failure in (
            (self.git("add", "appcast.xml", ".nojekyll"), "the change could not be staged"),
            (self.git("commit", "--quiet", "-S", "-m", message), "the commit could not be made (can git sign?)"),
        ):
            if self.runner.run(argv).status != 0:
                self.publish_failed(failure)

        commit = self.runner.run(self.git("rev-parse", "HEAD"), capture=True).out.strip()

        if self.runner.run(self.git("push", "--quiet", "origin", "gh-pages")).status != 0:
            self.check_push(commit)

        self.stage = "published"
        self.edit_release(release_notes, latest)

        print(f"Zutto {options.version}: {message}, done. GitHub Pages serve it within about ten minutes.")

    def release_notes(self):
        """The arguments that give the release its notes: the given ones above the
        build's text that the release has. Read before anything is published."""

        options = self.options

        if options.notes is None:
            return []

        body = self.output(
            ["gh", "release", "view", options.tag, "-R", REPO, "--json", "body", "-q", ".body"],
            f"the notes of the release {options.tag} cannot be read: nothing was published",
        )
        merged = os.path.join(self.work, "release-notes.md")

        with open(options.notes, encoding="utf-8") as file:
            notes = file.read()

        with open(merged, "w", encoding="utf-8") as file:
            file.write(merge_notes(notes, body))

        return ["--notes-file", merged]

    def check_push(self, commit):
        """A push that says it failed may have reached origin all the same, as when the
        connection broke after origin took it: origin is asked before anything is said."""

        fetched = self.runner.run(self.git("fetch", "--quiet", "origin", "gh-pages")).status == 0
        origin = self.runner.run(self.git("rev-parse", "origin/gh-pages"), capture=True)

        if fetched and origin.status == 0 and commit and origin.out.strip() == commit:
            print("The push said it failed, but origin's gh-pages has the commit: it was published.")

            return

        if not fetched:
            self.publish_failed("the push failed, and origin cannot be asked whether it took it", known=False)

        self.publish_failed("origin refused the push")

    def publish_failed(self, failure, known=True):
        """A commit that cannot be signed, or a push origin refuses, leaves the checkout as
        origin has it, so that the next run starts from what is published."""

        reset = self.runner.run(self.git("reset", "--quiet", "--hard", "origin/gh-pages")).status == 0
        cleaned = reset and self.runner.run(self.git("clean", "--quiet", "-fdx")).status == 0

        if not known:
            raise Failure(
                f"{failure}: whether it was published is not known, {self.pages} is set back to origin's gh-pages "
                "as last fetched, and the next run's diff shows what origin has"
            )

        if cleaned:
            raise Failure(f"{failure}: nothing was published, and {self.pages} is as origin's gh-pages again")

        raise Failure(f"{failure}: nothing was published; {self.pages} could not be set back, and the next run sets it back")

    def edit_release(self, release_notes, latest):
        """The release's flags and notes, once the feed is published: beta stays a
        prerelease, stable becomes a full release, the latest one only when no newer
        stable entry is in the feed, as when an older version is given again, and not the
        latest otherwise, which gh says only when asked. remove leaves the release alone."""

        options = self.options
        edit = ["gh", "release", "edit", options.tag, "-R", REPO]

        if options.what == "beta":
            edit += ["--prerelease"]
        elif options.what == "stable":
            edit += ["--prerelease=false", "--latest" if latest else "--latest=false"]
        else:
            return

        if self.runner.run(edit + release_notes).status != 0:
            raise Failure(
                f"Zutto {options.version} is in the published feed, but the release {options.tag} could not be "
                "changed: run the same command again (which publishes the entry anew and restarts a phased "
                "rollout's clock), or set its flags and notes on GitHub by hand"
            )


INTERRUPTED = {
    "before": "interrupted: nothing was published",
    "publishing": (
        "interrupted while committing and pushing: the push may have gone through; the next run sets the "
        "checkout back to origin's gh-pages, and its diff shows what origin has"
    ),
    "published": (
        "interrupted after the feed was published: the release's flags and notes may not be set; run the "
        "same command again, or set them on GitHub by hand"
    ),
}


def main(argv=None, runner=None, environment=None):
    rollout = None

    try:
        options = parse(sys.argv[1:] if argv is None else argv)
        rollout = Rollout(options, runner or Runner(), os.environ if environment is None else environment)
        rollout.run()
    except KeyboardInterrupt:
        sys.stdout.flush()
        print(f"\nrollout.py: {INTERRUPTED[rollout.stage if rollout else 'before']}", file=sys.stderr)

        return 130
    except Failure as failure:
        sys.stdout.flush()
        print(f"rollout.py: {failure}", file=sys.stderr)

        return 1
    except (OSError, UnicodeError, appcast.Refused) as error:
        sys.stdout.flush()
        print(f"rollout.py: {error}", file=sys.stderr)

        return 1

    return 0


if __name__ == "__main__":
    sys.exit(main())
