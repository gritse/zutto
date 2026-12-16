"""The rules of `appcast.py`. Run from the repository's root with

    python3 -I -m unittest discover -s Scripts -p 'appcast_test.py'
"""

import difflib
import io
import os
import sys
import tempfile
import unittest
import xml.etree.ElementTree as ET
from contextlib import redirect_stderr, redirect_stdout

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import appcast  # noqa: E402

S = "{" + appcast.SPARKLE + "}"
DATE = "Tue, 15 Dec 2026 21:00:00 +0000"
LATER = "Wed, 16 Dec 2026 09:00:00 +0000"
BUNDLE = "com.secfolder.Zutto"


class AppcastTests(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.TemporaryDirectory()
        self.feed = os.path.join(self.folder.name, "appcast.xml")

    def tearDown(self):
        self.folder.cleanup()

    def run_script(self, *args):
        """Runs the script's main as the command line would: its status, and what it
        wrote to standard output and standard error."""

        out, err = io.StringIO(), io.StringIO()

        with redirect_stdout(out), redirect_stderr(err):
            status = appcast.main(list(args))

        return status, out.getvalue(), err.getvalue()

    def add(self, version, build, *extra, bundle=BUNDLE, date=DATE):
        return self.run_script(
            "add", self.feed,
            "--bundle-id", bundle,
            "--version", version,
            "--build", str(build),
            "--minimum-system", "27.0",
            "--url", f"https://example.com/Zutto-{version}.zip",
            "--signature", f"sig-{version}",
            "--length", "1234",
            "--date", date,
            *extra,
        )

    def remove(self, version):
        return self.run_script("remove", self.feed, "--version", version)

    def text(self):
        with open(self.feed, encoding="utf-8") as file:
            return file.read()

    def items(self):
        return ET.parse(self.feed).getroot().find("channel").findall("item")

    def versions(self):
        return [item.findtext(S + "shortVersionString") for item in self.items()]

    def item(self, version):
        return next(item for item in self.items() if item.findtext(S + "shortVersionString") == version)

    # Making the feed

    def test_first_entry_makes_the_feed_with_its_bundle_identifier(self):
        status, _, _ = self.add("0.1.3", 5)

        root = ET.parse(self.feed).getroot()

        self.assertEqual(status, 0)
        self.assertEqual(root.tag, "rss")
        self.assertEqual(root.find("channel").findtext(S + "bundleIdentifier"), BUNDLE)
        self.assertEqual(self.versions(), ["0.1.3"])
        self.assertTrue(self.text().startswith('<?xml version="1.0" encoding="utf-8"?>\n<rss'))

    def test_entry_has_what_sparkle_reads(self):
        self.add("0.1.3", 5)

        item = self.item("0.1.3")
        enclosure = item.find("enclosure")

        self.assertEqual(item.findtext("title"), "Zutto 0.1.3")
        self.assertEqual(item.findtext("link"), "https://github.com/gritse/zutto/releases/tag/v0.1.3")
        self.assertEqual(item.findtext(S + "version"), "5")
        self.assertEqual(item.findtext(S + "minimumSystemVersion"), "27.0")
        self.assertEqual(item.findtext(S + "fullReleaseNotesLink"), "https://github.com/gritse/zutto/releases")
        self.assertEqual(item.findtext("pubDate"), DATE)
        self.assertEqual(enclosure.get("url"), "https://example.com/Zutto-0.1.3.zip")
        self.assertEqual(enclosure.get(S + "edSignature"), "sig-0.1.3")
        self.assertEqual(enclosure.get("length"), "1234")
        self.assertEqual(enclosure.get("type"), "application/octet-stream")
        self.assertIsNone(item.find(S + "channel"))
        self.assertIsNone(item.find(S + "phasedRolloutInterval"))
        self.assertIsNone(item.find("description"))

    def test_tag_is_taken_for_its_version(self):
        self.add("v0.1.3", 5)

        self.assertEqual(self.versions(), ["0.1.3"])

    def test_without_a_date_the_entry_is_dated_now(self):
        self.run_script(
            "add", self.feed, "--bundle-id", BUNDLE, "--version", "0.1.3", "--build", "5",
            "--minimum-system", "27.0", "--url", "u", "--signature", "s", "--length", "1",
        )

        date = self.item("0.1.3").findtext("pubDate")

        self.assertRegex(date, r"^\w{3}, \d{2} \w{3} \d{4} \d{2}:\d{2}:\d{2} \+0000$")

    # Channels, phases, notes

    def test_beta_entry_names_its_channel(self):
        self.add("0.1.3", 5, "--channel", "beta")

        self.assertEqual(self.item("0.1.3").findtext(S + "channel"), "beta")

    def test_another_channel_is_refused(self):
        status, _, err = self.add("0.1.3", 5, "--channel", "tip")

        self.assertEqual(status, 1)
        self.assertIn("tip", err)
        self.assertFalse(os.path.exists(self.feed))

    def test_promotion_is_the_same_entry_without_the_channel_and_dated_anew(self):
        self.add("0.1.3", 5, "--channel", "beta")
        self.add("0.1.3", 5, date=LATER)

        item = self.item("0.1.3")

        self.assertEqual(self.versions(), ["0.1.3"])
        self.assertIsNone(item.find(S + "channel"))
        self.assertEqual(item.findtext("pubDate"), LATER)

    def test_phased_rollout_has_its_interval_and_a_date(self):
        self.add("0.1.3", 5, "--phased", "86400")

        item = self.item("0.1.3")

        self.assertEqual(item.findtext(S + "phasedRolloutInterval"), "86400")
        self.assertEqual(item.findtext("pubDate"), DATE)

    def test_phased_rollout_of_no_time_is_refused(self):
        status, _, _ = self.add("0.1.3", 5, "--phased", "0")

        self.assertEqual(status, 1)

    def test_notes_are_the_entrys_markdown_description(self):
        notes = os.path.join(self.folder.name, "notes.md")

        with open(notes, "w", encoding="utf-8") as file:
            file.write("## What's new\n\n- Tabs <survive> & more\n")

        self.add("0.1.3", 5, "--notes", notes)

        description = self.item("0.1.3").find("description")

        self.assertEqual(description.get(S + "format"), "markdown")
        self.assertEqual(description.text, "## What's new\n\n- Tabs <survive> & more")
        self.assertIn("&lt;survive&gt; &amp; more", self.text())

    def test_promotion_without_notes_keeps_the_betas_notes(self):
        notes = os.path.join(self.folder.name, "notes.md")

        with open(notes, "w", encoding="utf-8") as file:
            file.write("Notes")

        self.add("0.1.3", 5, "--notes", notes, "--channel", "beta")
        self.add("0.1.3", 5)

        description = self.item("0.1.3").find("description")

        self.assertEqual(description.text, "Notes")
        self.assertEqual(description.get(S + "format"), "markdown")

    def test_notes_given_again_replace_the_ones_there(self):
        notes = os.path.join(self.folder.name, "notes.md")

        with open(notes, "w", encoding="utf-8") as file:
            file.write("First")

        self.add("0.1.3", 5, "--notes", notes, "--channel", "beta")

        with open(notes, "w", encoding="utf-8") as file:
            file.write("Second")

        self.add("0.1.3", 5, "--notes", notes)

        self.assertEqual(self.item("0.1.3").findtext("description"), "Second")

    def test_new_entry_without_notes_has_none(self):
        notes = os.path.join(self.folder.name, "notes.md")

        with open(notes, "w", encoding="utf-8") as file:
            file.write("Notes")

        self.add("0.1.3", 5, "--notes", notes)
        self.add("0.1.4", 6)

        self.assertIsNone(self.item("0.1.4").find("description"))

    def test_notes_with_characters_xml_cannot_carry_are_refused(self):
        self.add("0.1.3", 5)

        notes = os.path.join(self.folder.name, "notes.md")

        with open(notes, "w", encoding="utf-8") as file:
            file.write("Bell \x07 here")

        before = self.text()
        status, _, err = self.add("0.1.4", 6, "--notes", notes)

        self.assertEqual(status, 1)
        self.assertIn("well-formed", err)
        self.assertEqual(self.text(), before)

    # An entry is its version

    def test_entry_of_the_same_version_is_replaced(self):
        self.add("0.1.3", 5)
        self.add("0.1.3", 5, date=LATER)

        self.assertEqual(len(self.items()), 1)

    def test_another_version_with_the_same_build_is_refused_and_both_are_named(self):
        self.add("0.1.3", 5)

        before = self.text()
        status, _, err = self.add("0.1.4", 5)

        self.assertEqual(status, 1)
        self.assertIn("0.1.4 (build 5)", err)
        self.assertIn("0.1.3 (build 5)", err)
        self.assertEqual(self.text(), before)

    def test_same_version_with_another_build_is_refused_and_both_are_named(self):
        self.add("0.1.3", 5)

        before = self.text()
        status, _, err = self.add("0.1.3", 6)

        self.assertEqual(status, 1)
        self.assertIn("0.1.3 (build 6)", err)
        self.assertIn("0.1.3 (build 5)", err)
        self.assertEqual(self.text(), before)

    # One order by version and by build number

    def test_entries_are_written_newest_first(self):
        self.add("0.1.4", 6)
        self.add("0.1.3", 5)
        self.add("0.1.10", 12)

        self.assertEqual(self.versions(), ["0.1.10", "0.1.4", "0.1.3"])

    def test_higher_version_without_a_higher_build_is_refused_and_both_are_named(self):
        self.add("0.1.3", 5)

        before = self.text()
        status, _, err = self.add("0.1.4", 4)

        self.assertEqual(status, 1)
        self.assertIn("0.1.4 (build 4)", err)
        self.assertIn("0.1.3 (build 5)", err)
        self.assertEqual(self.text(), before)

    def test_lower_version_with_a_higher_build_is_refused(self):
        self.add("0.1.4", 6)

        status, _, _ = self.add("0.1.3", 7)

        self.assertEqual(status, 1)

    def test_version_that_is_not_numbers_is_refused(self):
        status, _, err = self.add("0.1.3-beta", 5)

        self.assertEqual(status, 1)
        self.assertIn("0.1.3-beta", err)

    def test_build_that_is_not_a_whole_number_is_refused(self):
        status, _, _ = self.add("0.1.3", "5a")

        self.assertEqual(status, 1)

    # One bundle identifier

    def test_entry_of_another_bundle_identifier_is_refused(self):
        self.add("0.1.3", 5)

        status, _, err = self.add("0.1.4", 6, bundle="com.secfolder.Zutto.debug")

        self.assertEqual(status, 1)
        self.assertIn("com.secfolder.Zutto.debug", err)
        self.assertEqual(self.versions(), ["0.1.3"])

    # The same layout every time

    def test_writing_the_same_entries_again_gives_the_same_file(self):
        self.add("0.1.3", 5)
        self.add("0.1.4", 6, "--channel", "beta")

        first = self.text()

        self.add("0.1.4", 6, "--channel", "beta")

        self.assertEqual(self.text(), first)

    def test_rollout_changes_only_the_lines_of_its_entry(self):
        self.add("0.1.3", 5)

        before = self.text().splitlines()

        self.add("0.1.4", 6)

        after = self.text().splitlines()
        diff = list(difflib.unified_diff(before, after, lineterm="", n=0))[2:]
        removed = [line for line in diff if line.startswith("-")]
        added = [line[1:] for line in diff if line.startswith("+")]

        self.assertEqual(removed, [])
        self.assertEqual(added[0], "    <item>")
        self.assertEqual(added[-1], "    </item>")
        self.assertIn("      <sparkle:shortVersionString>0.1.4</sparkle:shortVersionString>", added)

    def test_signed_feed_is_read_and_written_without_its_old_signature(self):
        self.add("0.1.3", 5)

        with open(self.feed, "a", encoding="utf-8") as file:
            file.write("<!-- sparkle-signatures:\nedSignature: abc\nlength: 1\n-->\n")

        self.add("0.1.4", 6)

        self.assertNotIn("sparkle-signatures", self.text())
        self.assertEqual(self.versions(), ["0.1.4", "0.1.3"])

    def test_entry_edited_by_hand_is_kept_as_it_is(self):
        self.add("0.1.3", 5)

        root = ET.parse(self.feed).getroot()
        root.find("channel/item").find(S + "minimumSystemVersion").text = "99.0"
        ET.ElementTree(root).write(self.feed, encoding="utf-8", xml_declaration=True)

        self.add("0.1.4", 6)

        self.assertEqual(self.item("0.1.3").findtext(S + "minimumSystemVersion"), "99.0")

    # Removing

    def test_remove_takes_the_entry_of_the_version_out(self):
        self.add("0.1.3", 5)
        self.add("0.1.4", 6)

        status, _, _ = self.remove("v0.1.4")

        self.assertEqual(status, 0)
        self.assertEqual(self.versions(), ["0.1.3"])

    def test_remove_of_a_version_that_is_not_there_changes_nothing_and_says_so(self):
        self.add("0.1.3", 5)

        before = self.text()
        status, out, _ = self.remove("0.1.9")

        self.assertEqual(status, 0)
        self.assertIn("nothing changed", out)
        self.assertEqual(self.text(), before)

    def test_remove_without_a_feed_changes_nothing(self):
        status, out, _ = self.remove("0.1.3")

        self.assertEqual(status, 0)
        self.assertIn("nothing changed", out)
        self.assertFalse(os.path.exists(self.feed))

    # The newest stable entry

    def test_latest_stable_is_the_newest_entry_without_a_channel(self):
        self.add("0.1.3", 5)
        self.add("0.1.4", 6)
        self.add("0.1.5", 7, "--channel", "beta")

        _, out, _ = self.run_script("latest-stable", self.feed)

        self.assertEqual(out.strip(), "0.1.4")

    def test_latest_stable_of_a_feed_with_betas_alone_is_nothing(self):
        self.add("0.1.5", 7, "--channel", "beta")

        status, out, _ = self.run_script("latest-stable", self.feed)

        self.assertEqual(status, 0)
        self.assertEqual(out, "")

    def test_latest_stable_version_is_what_latest_stable_prints(self):
        self.add("0.1.3", 5)
        self.add("0.1.4", 6, "--channel", "beta")

        self.assertEqual(appcast.latest_stable_version(self.feed), "0.1.3")

    def test_latest_stable_version_of_no_feed_is_none(self):
        self.assertIsNone(appcast.latest_stable_version(self.feed))

    def test_file_that_is_not_a_feed_is_refused(self):
        with open(self.feed, "w", encoding="utf-8") as file:
            file.write("<html/>")

        status, _, _ = self.add("0.1.3", 5)

        self.assertEqual(status, 1)


if __name__ == "__main__":
    unittest.main()
