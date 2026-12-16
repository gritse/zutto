"""What `rollout.py` decides, against a fake of the programs it runs. Run from the
repository's root with

    python3 -I -m unittest discover -s Scripts -p '*_test.py'
"""

import io
import os
import plistlib
import sys
import tempfile
import unittest
from unittest import mock
from contextlib import redirect_stderr, redirect_stdout

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import appcast  # noqa: E402
import rollout  # noqa: E402

KEY = "public-key-of-the-keychain"
BODY = "Built from abc123 by [this run](https://example.com).\n\nThe rest of the build's text.\n"

# What changes something outside the rollout's own temporary folder, but for the cache's
# reset to origin, which every run does.
WRITES = {"git add", "git commit", "git push", "git reset", "gh release edit"}

# The checks that come before anything is signed.
CHECKS = {"gh release download", "gh attestation verify", "ditto", "codesign --verify", "codesign -dv", "spctl", "xcrun stapler", "generate_keys"}


def name_of(argv):
    """A call's name: the program and what it is asked to do."""

    program = os.path.basename(argv[0])

    if program == "gh":
        return " ".join(argv[:3])

    if program == "git":
        arguments = argv[3:] if argv[1] == "-C" else argv[1:]

        if arguments[0] == "rev-parse":
            return f"git rev-parse {arguments[1]}"

        return f"git {arguments[0]}"

    if program == "codesign":
        return f"codesign {argv[1]}"

    if program == "xcrun":
        return f"xcrun {argv[1]}"

    if program == "sign_update":
        if "-p" in argv:
            return "sign_update -p"

        if "--verify" in argv:
            return "sign_update --verify"

        return "sign_update feed"

    return program


class FakeRunner:
    """Plays every program the rollout runs, and records each call."""

    def __init__(self):
        self.calls = []
        self.failing = set()
        self.info = {
            "CFBundleShortVersionString": "0.1.3",
            "CFBundleVersion": "5",
            "LSMinimumSystemVersion": "27.0",
            "CFBundleIdentifier": "com.secfolder.Zutto",
            "SUFeedURL": rollout.FEED,
            "SUPublicEDKey": KEY,
        }
        self.team = rollout.TEAM
        self.head = "aaa"
        self.origin = "aaa"
        self.status = ""
        self.body = BODY
        self.answer = "y"
        self.release_notes = None
        self.interrupting = None
        self.missing = set()
        self.push_lands = False
        self.failing_after_push = set()
        self.plist = None

    def names(self):
        return [name_of(argv) for argv in self.calls]

    def call(self, name):
        return next(argv for argv in self.calls if name_of(argv) == name)

    def run(self, argv, capture=False):
        assert isinstance(argv, list) and all(isinstance(argument, str) for argument in argv), argv

        self.calls.append(argv)
        name = name_of(argv)

        if name == self.interrupting:
            raise KeyboardInterrupt

        if name == "git push" and self.push_lands:
            self.origin = self.head

        pushed = any(name_of(call) == "git push" for call in self.calls[:-1])

        if name in self.failing or (pushed and name in self.failing_after_push):
            return rollout.Result(1, "", f"{name} failed\n")

        if name == "git commit":
            self.head = "ccc"

        if name == "git push":
            self.origin = self.head

        if name == "gh release download":
            folder = argv[argv.index("-D") + 1]

            with open(os.path.join(folder, argv[argv.index("-p") + 1]), "wb") as file:
                file.write(b"zip")

        if name == "ditto":
            contents = os.path.join(argv[-1], "Zutto.app", "Contents")
            os.makedirs(contents)

            with open(os.path.join(contents, "Info.plist"), "wb") as file:
                if self.plist is None:
                    plistlib.dump(self.info, file)
                else:
                    file.write(self.plist)

        if name == "sign_update feed":
            with open(argv[-1], "a", encoding="utf-8") as file:
                file.write("<!-- sparkle-signatures:\nedSignature: feed\nlength: 1\n-->\n")

        if name == "gh release edit" and "--notes-file" in argv:
            with open(argv[argv.index("--notes-file") + 1], encoding="utf-8") as file:
                self.release_notes = file.read()

        outputs = {
            "sign_update -p": "SIG\n",
            "generate_keys": KEY + "\n",
            "git rev-parse HEAD": self.head + "\n",
            "git rev-parse origin/gh-pages": self.origin + "\n",
            "git status": self.status,
            "gh release view": self.body,
        }
        errors = {"codesign -dv": f"Executable=/x\nTeamIdentifier={self.team}\n"}

        return rollout.Result(0, outputs.get(name, ""), errors.get(name, ""))

    def which(self, name):
        return None if name in self.missing else f"/usr/bin/{name}"

    def ask(self, question):
        if self.interrupting == "ask":
            raise KeyboardInterrupt

        return self.answer


class RolloutTests(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.TemporaryDirectory()
        self.root = self.folder.name
        self.sparkle = self.tool_folder(os.path.join(self.root, "sparkle"))
        self.pages = os.path.join(self.root, "pages")
        self.feed = os.path.join(self.pages, "appcast.xml")
        self.runner = FakeRunner()
        self.environment = {
            "HOME": self.root,
            "SPARKLE_BIN": self.sparkle,
            "ZUTTO_PAGES": self.pages,
            "ZUTTO_PAGES_REMOTE": "/remote/zutto.git",
        }

        os.makedirs(os.path.join(self.pages, ".git"))

    def tearDown(self):
        self.folder.cleanup()

    def tool_folder(self, folder, tools=("sign_update", "generate_keys")):
        os.makedirs(folder)

        for tool in tools:
            path = os.path.join(folder, tool)

            with open(path, "w", encoding="utf-8") as file:
                file.write("#!/bin/sh\n")

            os.chmod(path, 0o755)

        return folder

    def rollout(self, *args):
        """Runs the script's main as the command line would: its status, and what it
        wrote to standard output and standard error."""

        out, err = io.StringIO(), io.StringIO()

        with redirect_stdout(out), redirect_stderr(err):
            status = rollout.main(list(args), self.runner, self.environment)

        return status, out.getvalue(), err.getvalue()

    def entry(self, version, build, *extra, path=None):
        status = appcast.main([
            "add", path or self.feed,
            "--bundle-id", "com.secfolder.Zutto",
            "--version", version,
            "--build", str(build),
            "--minimum-system", "27.0",
            "--url", f"https://example.com/Zutto-{version}.zip",
            "--signature", "s",
            "--length", "1",
            *extra,
        ])

        self.assertEqual(status, 0)

    def text(self, path):
        with open(path, encoding="utf-8") as file:
            return file.read()

    def write(self, name, text):
        path = os.path.join(self.root, name)

        with open(path, "w", encoding="utf-8") as file:
            file.write(text)

        return path

    # The gh-pages checkout is a cache of origin's

    def test_cache_with_a_commit_origin_does_not_have_is_set_back_and_says_so(self):
        self.runner.origin = "bbb"

        status, out, _ = self.rollout("v0.1.3", "stable", "--yes")
        names = self.runner.names()

        self.assertEqual(status, 0)
        self.assertIn("had what origin's gh-pages does not", out)
        self.assertEqual(self.runner.call("git checkout")[3:], ["checkout", "--quiet", "--force", "-B", "gh-pages", "origin/gh-pages"])
        self.assertEqual(self.runner.call("git clean")[3:], ["clean", "--quiet", "-fdx"])
        self.assertLess(names.index("git fetch"), names.index("git checkout"))
        self.assertLess(names.index("git clean"), names.index("sign_update feed"))

    def test_cache_with_a_changed_file_is_set_back_and_says_so(self):
        self.runner.status = " M appcast.xml\n"

        status, out, _ = self.rollout("v0.1.3", "stable", "--yes")

        self.assertEqual(status, 0)
        self.assertIn("had what origin's gh-pages does not", out)
        self.assertIn("git checkout", self.runner.names())

    def test_cache_as_origin_has_it_is_set_to_origin_without_a_word(self):
        status, out, _ = self.rollout("v0.1.3", "stable", "--yes")

        self.assertEqual(status, 0)
        self.assertNotIn("had what origin's", out)
        self.assertIn("git checkout", self.runner.names())

    def test_cache_that_is_not_there_is_cloned_from_the_remote(self):
        os.rmdir(os.path.join(self.pages, ".git"))

        self.rollout("v0.1.3", "stable", "--yes")

        self.assertEqual(
            self.runner.call("git clone"),
            ["git", "clone", "--branch", "gh-pages", "--single-branch", "/remote/zutto.git", self.pages],
        )

    def test_commit_that_fails_sets_the_cache_back_and_publishes_nothing(self):
        self.runner.failing = {"git commit"}

        status, _, err = self.rollout("v0.1.3", "stable", "--yes")
        names = self.runner.names()

        self.assertEqual(status, 1)
        self.assertIn("the commit could not be made", err)
        self.assertIn("nothing was published", err)
        self.assertEqual(names[names.index("git commit") + 1:], ["git reset", "git clean"])
        self.assertEqual(self.runner.call("git reset")[3:], ["reset", "--quiet", "--hard", "origin/gh-pages"])

    def test_push_that_is_refused_sets_the_cache_back_and_touches_no_release(self):
        self.runner.failing = {"git push"}

        status, _, err = self.rollout("v0.1.3", "stable", "--yes", "--notes", self.write("notes.md", "Notes"))
        names = self.runner.names()

        self.assertEqual(status, 1)
        self.assertIn("origin refused the push: nothing was published", err)
        self.assertEqual(
            names[names.index("git push") + 1:],
            ["git fetch", "git rev-parse origin/gh-pages", "git reset", "git clean"],
        )
        self.assertNotIn("gh release edit", names)

    def test_beta_whose_push_is_refused_touches_no_release_either(self):
        self.runner.failing = {"git push"}

        status, _, _ = self.rollout("v0.1.3", "beta", "--yes", "--notes", self.write("notes.md", "Notes"))

        self.assertEqual(status, 1)
        self.assertNotIn("gh release edit", self.runner.names())

    def test_commit_is_signed_and_pushed_to_origin(self):
        self.rollout("v0.1.3", "stable", "--yes")

        self.assertEqual(self.runner.call("git add")[3:], ["add", "appcast.xml", ".nojekyll"])
        self.assertEqual(self.runner.call("git commit")[3:], ["commit", "--quiet", "-S", "-m", "Roll out Zutto 0.1.3"])
        self.assertEqual(self.runner.call("git push")[3:], ["push", "--quiet", "origin", "gh-pages"])
        self.assertTrue(os.path.exists(os.path.join(self.pages, ".nojekyll")))
        self.assertIn("<sparkle:shortVersionString>0.1.3</sparkle:shortVersionString>", self.text(self.feed))

    # The release's flags

    def test_stable_that_is_the_newest_stable_entry_is_the_latest_release(self):
        self.entry("0.1.2", 4)

        self.rollout("v0.1.3", "stable", "--yes")

        self.assertEqual(
            self.runner.call("gh release edit"),
            ["gh", "release", "edit", "v0.1.3", "-R", "gritse/zutto", "--prerelease=false", "--latest"],
        )

    def test_stable_older_than_a_stable_entry_is_a_full_release_but_not_the_latest(self):
        self.entry("0.1.4", 6)

        self.rollout("v0.1.3", "stable", "--yes")

        self.assertEqual(
            self.runner.call("gh release edit"),
            ["gh", "release", "edit", "v0.1.3", "-R", "gritse/zutto", "--prerelease=false", "--latest=false"],
        )

    def test_stable_older_than_a_beta_alone_is_the_latest(self):
        self.entry("0.1.4", 6, "--channel", "beta")

        self.rollout("v0.1.3", "stable", "--yes")

        self.assertIn("--latest", self.runner.call("gh release edit"))

    def test_beta_stays_a_prerelease_after_the_push(self):
        self.rollout("v0.1.3", "beta", "--yes")

        names = self.runner.names()

        self.assertEqual(self.runner.call("gh release edit"), ["gh", "release", "edit", "v0.1.3", "-R", "gritse/zutto", "--prerelease"])
        self.assertEqual(names[-1], "gh release edit")
        self.assertIn("<sparkle:channel>beta</sparkle:channel>", self.text(self.feed))

    def test_remove_leaves_the_release_alone(self):
        self.entry("0.1.3", 5)
        self.entry("0.1.2", 4)

        status, _, _ = self.rollout("v0.1.3", "remove", "--yes")

        self.assertEqual(status, 0)
        self.assertFalse(any(name.startswith("gh ") for name in self.runner.names()))
        self.assertEqual(self.runner.call("git commit")[-1], "Take Zutto 0.1.3 out of the appcast")
        self.assertNotIn("0.1.3", self.text(self.feed).replace("0.1.2", ""))

    def test_release_that_cannot_be_edited_says_the_feed_is_published(self):
        self.runner.failing = {"gh release edit"}

        status, _, err = self.rollout("v0.1.3", "stable", "--yes")

        self.assertEqual(status, 1)
        self.assertIn("is in the published feed", err)
        self.assertNotIn("git reset", self.runner.names())

    # The release's notes

    def test_notes_go_above_the_builds_text_with_a_blank_line_between(self):
        self.assertEqual(rollout.merge_notes("## New\n\n- Tabs", BODY), "## New\n\n- Tabs\n\n" + BODY)

    def test_trailing_blank_lines_of_the_notes_are_one_blank_line(self):
        self.assertEqual(rollout.merge_notes("Notes\n\n\n", BODY), "Notes\n\n" + BODY)

    def test_second_rollout_replaces_the_notes_of_the_first(self):
        first = rollout.merge_notes("First notes\n", BODY)

        self.assertEqual(rollout.merge_notes("Second notes\n", first), "Second notes\n\n" + BODY)

    def test_body_without_the_builds_text_is_kept_below_the_notes(self):
        self.assertEqual(rollout.merge_notes("Notes", "Written by hand.\n"), "Notes\n\nWritten by hand.\n")

    def test_notes_are_merged_into_the_release_and_the_entry(self):
        self.runner.body = rollout.merge_notes("Old notes", BODY)

        self.rollout("v0.1.3", "stable", "--yes", "--notes", self.write("notes.md", "## New\n\nTabs\n"))

        self.assertEqual(self.runner.release_notes, "## New\n\nTabs\n\n" + BODY)
        self.assertIn("--notes-file", self.runner.call("gh release edit"))
        self.assertIn("<description sparkle:format=\"markdown\">## New", self.text(self.feed))

    def test_without_notes_the_release_keeps_its_own(self):
        self.rollout("v0.1.3", "stable", "--yes")

        self.assertNotIn("gh release view", self.runner.names())
        self.assertNotIn("--notes-file", self.runner.call("gh release edit"))

    # A dry run

    def test_dry_run_makes_no_call_that_writes_anything(self):
        self.entry("0.1.2", 4)

        before = self.text(self.feed)
        status, out, _ = self.rollout("v0.1.3", "stable", "--dry-run", "--notes", self.write("notes.md", "Notes"))

        self.assertEqual(status, 0)
        self.assertIn("Dry run: nothing was published.", out)
        self.assertIn("+      <sparkle:shortVersionString>0.1.3</sparkle:shortVersionString>", out)
        self.assertEqual(WRITES & set(self.runner.names()), set())
        self.assertNotIn("gh release view", self.runner.names())
        self.assertEqual(self.text(self.feed), before)
        self.assertFalse(os.path.exists(os.path.join(self.pages, ".nojekyll")))

    def test_dry_run_of_remove_makes_no_call_that_writes_anything(self):
        self.entry("0.1.3", 5)

        status, _, _ = self.rollout("v0.1.3", "remove", "--dry-run")

        self.assertEqual(status, 0)
        self.assertEqual(WRITES & set(self.runner.names()), set())

    def test_dry_run_of_a_test_leaves_the_folders_feed_alone(self):
        folder, key = self.make_test_folder()

        status, _, _ = self.rollout("--test", folder, "--key-file", key, "v0.1.3", "stable", "--dry-run")

        self.assertEqual(status, 0)
        self.assertFalse(os.path.exists(os.path.join(folder, "appcast.xml")))

    def test_answer_that_is_not_yes_publishes_nothing(self):
        self.runner.answer = "n"

        status, _, err = self.rollout("v0.1.3", "stable")

        self.assertEqual(status, 1)
        self.assertIn("nothing was published", err)
        self.assertEqual(WRITES & set(self.runner.names()), set())

    def test_rollout_that_changes_nothing_publishes_nothing(self):
        self.entry("0.1.2", 4)

        status, out, _ = self.rollout("v0.1.3", "remove", "--yes")

        self.assertEqual(status, 0)
        self.assertIn("Nothing to roll out.", out)
        self.assertEqual(WRITES & set(self.runner.names()), set())

    # Nothing is signed before the checks pass

    def test_checks_come_before_anything_is_signed(self):
        self.rollout("v0.1.3", "stable", "--yes")

        names = self.runner.names()
        first_signature = min(index for index, name in enumerate(names) if name.startswith("sign_update"))

        self.assertEqual(names[first_signature], "sign_update -p")
        self.assertEqual(CHECKS - set(names[:first_signature]), set())
        self.assertEqual(
            self.runner.call("gh attestation verify")[4:],
            [
                "--repo", "gritse/zutto",
                "--signer-workflow", "gritse/zutto/.github/workflows/release.yml",
                "--source-ref", "refs/tags/v0.1.3",
            ],
        )
        self.assertLess(names.index("gh release download"), names.index("gh attestation verify"))
        self.assertLess(names.index("gh attestation verify"), names.index("ditto"))

    def test_nothing_is_signed_when_a_check_fails(self):
        cases = {
            "gh release download": "cannot be downloaded",
            "gh attestation verify": "no attestation that release.yml built it from v0.1.3",
            "ditto": "cannot be unpacked",
            "codesign --verify": "code signature is not valid",
            "spctl": "Gatekeeper refuses the app",
            "xcrun stapler": "no valid notarization ticket",
            "generate_keys": "the Keychain has no key",
        }

        for failing, said in cases.items():
            with self.subTest(failing=failing):
                self.runner = FakeRunner()
                self.runner.failing = {failing}

                status, _, err = self.rollout("v0.1.3", "stable", "--yes")

                self.assertEqual(status, 1)
                self.assertIn(said, err)
                self.assertFalse(any(name.startswith("sign_update") for name in self.runner.names()))

    def test_nothing_is_signed_when_the_app_is_not_what_the_release_says(self):
        cases = {
            "the team": ("team", "OTHERTEAM", "signed by team 'OTHERTEAM'"),
            "the version": ("CFBundleShortVersionString", "0.1.4", "the app is version 0.1.4"),
            "the build number": ("CFBundleVersion", "5a", "not a whole number"),
            "the feed": ("SUFeedURL", "http://127.0.0.1:8377/appcast.xml", "could never be updated through this feed"),
            "the key": ("SUPublicEDKey", "another", "could not be updated from with this key"),
        }

        for case, (key, value, said) in cases.items():
            with self.subTest(case=case):
                self.runner = FakeRunner()

                if key == "team":
                    self.runner.team = value
                else:
                    self.runner.info[key] = value

                status, _, err = self.rollout("v0.1.3", "stable", "--yes")

                self.assertEqual(status, 1)
                self.assertIn(said, err)
                self.assertFalse(any(name.startswith("sign_update") for name in self.runner.names()))

    def test_info_plist_without_a_value_is_refused_by_name(self):
        del self.runner.info["SUPublicEDKey"]

        status, _, err = self.rollout("v0.1.3", "stable", "--yes")

        self.assertEqual(status, 1)
        self.assertIn("Info.plist has no SUPublicEDKey", err)

    def test_release_is_signed_with_the_keychains_key(self):
        self.rollout("v0.1.3", "stable", "--yes")

        signature = self.runner.call("sign_update -p")

        self.assertEqual(signature[0], os.path.join(self.sparkle, "sign_update"))
        self.assertEqual(signature[1:3], ["--account", "zutto"])
        self.assertEqual(self.runner.call("sign_update --verify")[1:3], ["--account", "zutto"])
        self.assertIn('url="https://github.com/gritse/zutto/releases/download/v0.1.3/Zutto-0.1.3.zip"', self.text(self.feed))
        self.assertIn('sparkle:edSignature="SIG"', self.text(self.feed))

    # A test rollout

    def make_test_folder(self):
        folder = os.path.join(self.root, "feed")
        key = self.write("key.txt", "seed")

        os.makedirs(folder)

        with open(os.path.join(folder, "Zutto-0.1.3.zip"), "wb") as file:
            file.write(b"zip")

        self.runner.info["SUFeedURL"] = "http://127.0.0.1:8377/appcast.xml"

        return folder, key

    def test_test_rollout_writes_the_folders_feed_with_the_key_file_and_runs_neither_gh_nor_git(self):
        folder, key = self.make_test_folder()

        status, out, _ = self.rollout("--test", folder, "--key-file", key, "v0.1.3", "stable", "--yes")
        feed = self.text(os.path.join(folder, "appcast.xml"))
        names = self.runner.names()

        self.assertEqual(status, 0)
        self.assertIn("has Zutto 0.1.3 (stable)", out)
        self.assertFalse(any(name.startswith(("gh ", "git ")) for name in names))
        self.assertNotIn("spctl", names)
        self.assertNotIn("generate_keys", names)
        self.assertEqual(self.runner.call("sign_update -p")[1:3], ["--ed-key-file", key])
        self.assertIn('url="http://127.0.0.1:8377/Zutto-0.1.3.zip"', feed)
        self.assertIn("sparkle-signatures", feed)

    def test_test_rollout_checks_the_code_signature(self):
        folder, key = self.make_test_folder()

        self.rollout("--test", folder, "--key-file", key, "v0.1.3", "stable", "--yes")

        verify = self.runner.call("codesign --verify")

        self.assertEqual(verify[:4], ["codesign", "--verify", "--deep", "--strict"])
        self.assertTrue(verify[4].endswith("/unpacked/Zutto.app"))

        feed = os.path.join(folder, "appcast.xml")
        before = self.text(feed)
        self.runner = FakeRunner()
        self.runner.info["SUFeedURL"] = "http://127.0.0.1:8377/appcast.xml"
        self.runner.failing = {"codesign --verify"}

        status, _, err = self.rollout("--test", folder, "--key-file", key, "v0.1.3", "stable", "--yes")

        self.assertEqual(status, 1)
        self.assertIn("code signature is not valid", err)
        self.assertFalse(any(name.startswith("sign_update") for name in self.runner.names()))
        self.assertEqual(self.text(feed), before)

    def test_test_rollout_without_the_zip_says_so(self):
        folder, key = self.make_test_folder()
        os.remove(os.path.join(folder, "Zutto-0.1.3.zip"))

        status, _, err = self.rollout("--test", folder, "--key-file", key, "v0.1.3", "stable", "--yes")

        self.assertEqual(status, 1)
        self.assertIn(f"no Zutto-0.1.3.zip in {folder}", err)
        self.assertEqual(self.runner.calls, [])

    @unittest.skipIf(hasattr(os, "geteuid") and os.geteuid() == 0, "root writes anywhere")
    def test_test_rollout_into_a_folder_it_cannot_write_says_so(self):
        folder, key = self.make_test_folder()
        os.chmod(folder, 0o500)

        try:
            status, _, err = self.rollout("--test", folder, "--key-file", key, "v0.1.3", "stable", "--yes")
        finally:
            os.chmod(folder, 0o700)

        self.assertEqual(status, 1)
        self.assertIn(f"the feed cannot be written to {folder}/appcast.xml", err)

    def test_test_rollout_takes_another_base(self):
        folder, key = self.make_test_folder()
        self.runner.info["SUFeedURL"] = "http://127.0.0.1:9000/appcast.xml"

        status, _, _ = self.rollout("--test", folder, "--key-file", key, "--url", "http://127.0.0.1:9000/", "v0.1.3", "beta", "--yes")

        self.assertEqual(status, 0)
        self.assertIn('url="http://127.0.0.1:9000/Zutto-0.1.3.zip"', self.text(os.path.join(folder, "appcast.xml")))

    def test_test_rollout_refuses_a_release_build(self):
        folder, key = self.make_test_folder()
        self.runner.info["SUFeedURL"] = rollout.FEED

        status, _, err = self.rollout("--test", folder, "--key-file", key, "v0.1.3", "stable", "--yes")

        self.assertEqual(status, 1)
        self.assertIn("could never be updated through this feed", err)

    def test_test_needs_a_key_file_and_a_release_takes_none(self):
        folder, key = self.make_test_folder()

        status, _, err = self.rollout("--test", folder, "v0.1.3", "stable")

        self.assertEqual(status, 1)
        self.assertIn("--test needs --key-file", err)

        status, _, err = self.rollout("--key-file", key, "v0.1.3", "stable")

        self.assertEqual(status, 1)
        self.assertIn("--key-file is for --test alone", err)

    # Sparkle's tools

    def test_sparkle_bin_without_a_tool_names_it(self):
        os.remove(os.path.join(self.sparkle, "generate_keys"))

        status, _, err = self.rollout("v0.1.3", "stable")

        self.assertEqual(status, 1)
        self.assertIn(f"there is no generate_keys in {self.sparkle}, which SPARKLE_BIN names", err)
        self.assertEqual(self.runner.calls, [])

    def test_without_sparkle_bin_the_tools_are_zuttos_derived_data(self):
        del self.environment["SPARKLE_BIN"]
        derived = os.path.join(self.root, "Library/Developer/Xcode/DerivedData")
        tools = self.tool_folder(os.path.join(derived, "Zutto-abc/SourcePackages/artifacts/sparkle/Sparkle/bin"))
        self.tool_folder(os.path.join(derived, "Other-abc/SourcePackages/artifacts/sparkle/Sparkle/bin"))

        self.rollout("v0.1.3", "stable", "--yes")

        self.assertEqual(self.runner.call("sign_update -p")[0], os.path.join(tools, "sign_update"))

    def test_without_sparkle_bin_or_derived_data_it_says_where_to_build(self):
        del self.environment["SPARKLE_BIN"]
        self.tool_folder(os.path.join(self.root, "Library/Developer/Xcode/DerivedData/Other-abc/SourcePackages/artifacts/sparkle/Sparkle/bin"))

        status, _, err = self.rollout("v0.1.3", "stable")

        self.assertEqual(status, 1)
        self.assertIn("Sparkle's tools are not found in Zutto's DerivedData", err)

    def test_derived_data_without_sign_update_names_it(self):
        del self.environment["SPARKLE_BIN"]
        self.tool_folder(
            os.path.join(self.root, "Library/Developer/Xcode/DerivedData/Zutto-abc/SourcePackages/artifacts/sparkle/Sparkle/bin"),
            tools=("generate_keys",),
        )

        status, _, err = self.rollout("v0.1.3", "stable")

        self.assertEqual(status, 1)
        self.assertIn("there is no sign_update in", err)
        self.assertIn("which Zutto's DerivedData names", err)

    # A call that fails stops the rollout, and nothing is written

    def test_failing_call_stops_the_rollout_and_writes_nothing(self):
        cases = {
            "git clone": "cannot be cloned from /remote/zutto.git",
            "git fetch": "cannot be fetched",
            "git checkout": "cannot be set to origin's gh-pages",
            "git clean": "cannot be cleaned",
            "sign_update feed": "the appcast cannot be signed",
            "sign_update --verify": "the appcast's signature does not verify",
            "gh release view": "the notes of the release v0.1.3 cannot be read: nothing was published",
        }

        for failing, said in cases.items():
            with self.subTest(failing=failing):
                self.runner = FakeRunner()
                self.runner.failing = {failing}

                if failing == "git clone":
                    os.rmdir(os.path.join(self.pages, ".git"))

                status, _, err = self.rollout("v0.1.3", "stable", "--yes", "--notes", self.write("notes.md", "Notes"))

                self.assertEqual(status, 1)
                self.assertIn(said, err)
                self.assertEqual(self.runner.names()[-1], failing)
                self.assertEqual(WRITES & set(self.runner.names()), set())
                self.assertFalse(os.path.exists(self.feed))
                self.assertIsNone(self.runner.release_notes)

                if failing == "git clone":
                    os.makedirs(os.path.join(self.pages, ".git"))

    def test_missing_gh_or_git_stops_before_anything_runs(self):
        for tool in ("gh", "git"):
            with self.subTest(tool=tool):
                self.runner = FakeRunner()
                self.runner.missing = {tool}

                status, _, err = self.rollout("v0.1.3", "stable", "--yes")

                self.assertEqual(status, 1)
                self.assertIn(f"{tool} is needed", err)
                self.assertEqual(self.runner.calls, [])

    # Interrupted

    def test_interrupt_before_the_commit_says_nothing_was_published(self):
        for interrupting, args in (
            ("gh attestation verify", ["--yes"]),
            ("ask", []),
            ("gh release view", ["--yes", "--notes", self.write("notes.md", "Notes")]),
        ):
            with self.subTest(interrupting=interrupting):
                self.runner = FakeRunner()
                self.runner.interrupting = interrupting

                status, _, err = self.rollout("v0.1.3", "stable", *args)

                self.assertEqual(status, 130)
                self.assertIn("rollout.py: interrupted: nothing was published", err)
                self.assertEqual(WRITES & set(self.runner.names()), set())

    def test_interrupt_during_the_push_says_it_may_have_gone_through(self):
        self.runner.interrupting = "git push"

        status, _, err = self.rollout("v0.1.3", "stable", "--yes")

        self.assertEqual(status, 130)
        self.assertIn("the push may have gone through", err)
        self.assertIn("the next run sets the checkout back", err)
        self.assertNotIn("nothing was published", err)

    def test_interrupt_after_the_push_says_the_feed_is_published(self):
        self.runner.interrupting = "gh release edit"

        status, _, err = self.rollout("v0.1.3", "stable", "--yes")

        self.assertEqual(status, 130)
        self.assertIn("interrupted after the feed was published", err)

    # A push that says it failed

    def test_push_that_failed_but_reached_origin_is_published(self):
        self.runner.failing = {"git push"}
        self.runner.push_lands = True

        status, out, _ = self.rollout("v0.1.3", "stable", "--yes")

        self.assertEqual(status, 0)
        self.assertIn("origin's gh-pages has the commit: it was published", out)
        self.assertNotIn("git reset", self.runner.names())
        self.assertIn("gh release edit", self.runner.names())

    def test_push_that_failed_when_origin_cannot_be_asked_says_it_is_not_known(self):
        self.runner.failing = {"git push"}
        self.runner.failing_after_push = {"git fetch"}

        status, _, err = self.rollout("v0.1.3", "stable", "--yes")

        self.assertEqual(status, 1)
        self.assertIn("whether it was published is not known", err)
        self.assertNotIn("nothing was published", err)
        self.assertIn("git reset", self.runner.names())
        self.assertNotIn("gh release edit", self.runner.names())

    def test_release_that_cannot_be_edited_can_be_rolled_out_again(self):
        self.runner.failing = {"gh release edit"}

        _, _, err = self.rollout("v0.1.3", "stable", "--yes")

        self.assertIn("run the same command again", err)
        self.assertIn("or set its flags and notes on GitHub by hand", err)

    def test_latest_is_decided_from_the_new_feed_before_the_commit(self):
        names = []
        decide = appcast.latest_stable_version

        def deciding(path):
            names.append(self.runner.names()[-1])

            return decide(path)

        with mock.patch.object(appcast, "latest_stable_version", deciding):
            self.rollout("v0.1.3", "stable", "--yes")

        self.assertEqual(names, ["sign_update --verify"])
        self.assertIn("--latest", self.runner.call("gh release edit"))

    def test_beta_with_notes_gives_the_release_its_notes(self):
        self.rollout("v0.1.3", "beta", "--yes", "--notes", self.write("notes.md", "Beta notes"))

        edit = self.runner.call("gh release edit")

        self.assertEqual(edit[6:8], ["--prerelease", "--notes-file"])
        self.assertEqual(self.runner.release_notes, "Beta notes\n\n" + BODY)

    # What cannot be read or written is said, without a traceback

    def test_info_plist_that_is_not_a_plist_is_said(self):
        for content in (b"<?xml version='1.0'?><plist><dict><key>a", b"not a plist"):
            with self.subTest(content=content):
                self.runner = FakeRunner()
                self.runner.plist = content

                status, _, err = self.rollout("v0.1.3", "stable", "--yes")

                self.assertEqual(status, 1)
                self.assertIn("the app's Info.plist cannot be read", err)
                self.assertFalse(any(name.startswith("sign_update") for name in self.runner.names()))

    def test_notes_that_are_not_utf8_are_refused_before_anything_runs(self):
        notes = os.path.join(self.root, "notes.md")

        with open(notes, "wb") as file:
            file.write(b"caf\xe9")

        status, _, err = self.rollout("v0.1.3", "stable", "--yes", "--notes", notes)

        self.assertEqual(status, 1)
        self.assertIn("are not UTF-8 text", err)
        self.assertEqual(self.runner.calls, [])

    def test_pages_named_without_a_folder_is_taken_from_the_current_folder(self):
        self.environment["ZUTTO_PAGES"] = "pages"
        here = os.getcwd()
        os.chdir(self.root)

        try:
            status, _, _ = self.rollout("v0.1.3", "stable", "--yes")
        finally:
            os.chdir(here)

        self.assertEqual(status, 0)
        self.assertEqual(self.runner.call("git fetch")[2], os.path.realpath(self.pages))

    def test_bundle_identifier_that_looks_like_an_option_is_only_a_value(self):
        self.runner.info["CFBundleIdentifier"] = "--odd"

        status, _, _ = self.rollout("v0.1.3", "stable", "--yes")

        self.assertEqual(status, 0)
        self.assertIn("<sparkle:bundleIdentifier>--odd</sparkle:bundleIdentifier>", self.text(self.feed))

    def test_error_of_the_system_is_said_without_a_traceback(self):
        def failing(argv, capture=False):
            raise PermissionError(13, "Permission denied", argv[0])

        self.runner.run = failing

        status, _, err = self.rollout("v0.1.3", "stable", "--yes")

        self.assertEqual(status, 1)
        self.assertIn("rollout.py: [Errno 13] Permission denied", err)

    # The command line

    def test_command_line_that_is_not_one_is_refused(self):
        for args in ([], ["v0.1.3"], ["v0.1.3", "tip"], ["v0.1.3", "stable", "--now"], ["v0.1.3", "stable", "--notes"]):
            with self.subTest(args=args):
                status, _, err = self.rollout(*args)

                self.assertEqual(status, 1)
                self.assertIn("usage: rollout.py", err)

    def test_tag_without_its_v_is_refused(self):
        status, _, err = self.rollout("0.1.3", "stable")

        self.assertEqual(status, 1)
        self.assertIn("the tag is v<version>", err)

    def test_remove_takes_no_notes_and_no_phases(self):
        status, _, err = self.rollout("v0.1.3", "remove", "--phased", "60")

        self.assertEqual(status, 1)
        self.assertIn("remove takes neither --phased nor --notes", err)

    def test_phased_rollout_puts_its_interval_into_the_entry(self):
        self.rollout("v0.1.3", "stable", "--yes", "--phased", "86400")

        self.assertIn("<sparkle:phasedRolloutInterval>86400</sparkle:phasedRolloutInterval>", self.text(self.feed))

    def test_phased_rollout_of_words_is_refused_before_anything_runs(self):
        status, _, err = self.rollout("v0.1.3", "stable", "--phased", "a day")

        self.assertEqual(status, 1)
        self.assertIn("--phased takes a number of seconds", err)
        self.assertEqual(self.runner.calls, [])

    def test_entry_the_feed_refuses_publishes_nothing(self):
        self.entry("0.1.4", 4)

        status, _, err = self.rollout("v0.1.3", "stable", "--yes")

        self.assertEqual(status, 1)
        self.assertIn("rollout.py: the appcast refuses it: 0.1.3 (build 5) is out of order", err)
        self.assertEqual(WRITES & set(self.runner.names()), set())


class RunnerTests(unittest.TestCase):
    """The real runner, with programs every system has."""

    def test_missing_program_is_127_with_the_reason(self):
        result = rollout.Runner().run(["/nonexistent/zutto-no-such-program"], capture=True)

        self.assertEqual(result.status, 127)
        self.assertIn("/nonexistent/zutto-no-such-program", result.err)
        self.assertIn("No such file or directory", result.err)

    def test_capture_hands_back_both_outputs_and_the_status(self):
        result = rollout.Runner().run(
            [sys.executable, "-I", "-c", "import sys; print('out'); print('err', file=sys.stderr); sys.exit(3)"],
            capture=True,
        )

        self.assertEqual((result.status, result.out, result.err), (3, "out\n", "err\n"))

    def test_which_finds_a_program_on_the_path_and_not_one_that_is_not(self):
        runner = rollout.Runner()

        self.assertIsNotNone(runner.which("sh"))
        self.assertIsNone(runner.which("zutto-no-such-program"))


if __name__ == "__main__":
    unittest.main()
