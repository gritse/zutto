# Versions and compatibility

What each part of Zutto is numbered by, how two parts tell whether they work together, and which releases work with which. What keeps its meaning for good, places, labels and words, is in `project-structure.md` ("What follows keeps its meaning for good"); this file says only which numbers decide, and where to read them.

It is kept true by the change that alters it: the PR that raises the version adds the row of the release it begins, and a change to any number below before that release is tagged changes that row, in the same commit.

## The parts and their numbers

- **The release**: `MARKETING_VERSION`, set once for the whole project in `Zutto.xcodeproj/project.xcproj` (from 0.1.1; 0.1 had a version per target). A new feature raises it once, by one patch step, in its first PR, whatever number of PRs the feature takes; a change only to the rules or the README does not. The tag is `v<version>`, and `release.yml` and the release tool (`Tools/release/`) refuse a tag that is not the app's version.
- **Build numbers**: `CURRENT_PROJECT_VERSION`, per target, raised by one with the release and never used twice. They, not the version, are what is compared:
  - **Zutto**, the app: Sparkle updates by it (`CFBundleVersion`), and the release tool puts a release into the appcast's beta slot only when its build number is above the stable slot's.
  - **Zutto Agent**: decides which of two agents keeps the catalog (`AgentOrder`: the build number, then when the copy was installed, on Linux when its file last changed). `ZuttoRelay/build.sh` compiles it into `zutto-session` for Linux (`ZuttoAgentNumber`), whose agent says it as `agent` in its answer to `hello`. From 0.1.7 an agent, on a Mac and on Linux, says the release beside it, as `agent_version`, for the person to read: nothing compares it. It is text for good, as every field of that answer keeps its type: an answer with another type in it cannot be read at all, by a window or by another agent at a hand-over.
  - `zutto`, the app's tool, and the other targets have the project's, and nothing compares them: the tool is inside the app, and the app points its link at its own at every launch (`ToolLink`).
- **The catalog protocol**, between a Zutto and an agent on this Mac or a machine in the list: `CatalogVersion.current`, `version` and `min_version`. The two speak the highest version both take, or the `hello` is refused (64), which the window says as an older or a newer version (`CatalogTrouble.olderVersion`, `.otherVersion`). 0.1.4 raised the least version to 2, for splits, and 0.1.6 to 4, for folders and one order of them and the workspaces (3 was a step of the same release, which no release has): a Zutto and an agent before each are refused by it, and refuse it. Zutto for Android speaks this protocol, too, and is released apart from this app, so a raised `min_version` can lock it out: the PR that raises it says so, and the release waits until an Android app that speaks the new version is out, or its notes say that the Android app does not work with it yet. The hand-over between two agents is pinned to version 1 for good (`CatalogRequest.handoverHello`, `CatalogVersion.handover`), and so is the app's asking the keeper who it is (`AgentConnection`): an agent that speaks no version in common with it answers it all the same and takes only `retire` and `ping` after it.
- **The session protocol**, between a window or a watcher and a session (`Wire/`): `WireHello.current`, `version` and `min_version`, and feature words (`WireFeature`) used only when both sides name them. A change to what a feature means takes a new word (`paint-2` after `paint-1`), never a changed meaning.
- **The least Linux agent**: `LinuxAgent.least`, the lowest Zutto Agent build number a Zutto takes on a Linux machine; below it the machine's header says the agent is too old. An agent that says no number is taken as it is.
- **What is compiled into each app**: the catalog protocol's versions (`CatalogVersion`), the session protocol's versions and its feature words (`WireHello`, `WireFeature`), all in `ZuttoProtocol`, and the least Linux agent (`LinuxAgent.least`, in `ZuttoClient`) are in libraries that the Mac app links and an app for iOS is to link. Each app has them as of its own build, and the two are not released together: a raise reaches an app only with that app's next release. Meanwhile an app built before a raise of a protocol's least version is refused by what has it, or refuses it; a feature word that only one side names is not used; and an app built before a raise of the least Linux agent goes on taking the agents below it.
- **The files an agent and a Zutto keep**: the catalog's format (`CatalogFile.format`), which an agent that does not know it never serves or writes over, and the layout's version (`SavedLayout.currentVersion`), whose newer file an older Zutto leaves alone. They decide what a downgrade can read: once 0.1.4's agent has committed a change, the file is format 2, which an agent before it refuses, serving no catalog, and once 0.1.6's has, format 3, which 0.1.4's and 0.1.5's refuse.
- **The daemon's version**: `daemon` in the answer to `hello`, 2 on a per-build socket (`DaemonReply.version`) and 3 on the agent's socket (`CatalogReply.daemonVersion`). Nothing compares it.
- **The least macOS**: the project's `MACOSX_DEPLOYMENT_TARGET`, which the appcast says for each entry from the app's `LSMinimumSystemVersion`.
- **Reading what is installed**: `zutto --version` for the app; `zutto-session --version`, which prints `zutto-session <version>, build <number>` from 0.1.3 and is usage before.

## Which works with which

- **A Zutto and this Mac's agent**: the one that keeps the catalog, whichever app's it is, when the two share a catalog version. A newer app's agent takes the catalog over from an older one's (`AgentOrder`), never the other way round, and an older app uses a newer one's that keeps it (`DaemonRoute`, `anotherKeeper`).
- **A Zutto and a Mac in the list**: when they share a catalog version, through the link of the asking Zutto's build kind (`Zutto/` or `Zutto.debug/`): a Release Zutto reaches only a Release Zutto's agent there.
- **A Zutto and a Linux machine**, from 0.1.3: an agent of its own kind (`ZUTTO_AGENT_KIND`) with a catalog version in common and a build number of at least `LinuxAgent.least`. A `zutto-session` from before 0.1.3 has no agent: it answers `connect` with usage (64), which is said as too old.
- **A Zutto before 0.1.3 and a Linux machine with 0.1.3's `zutto-session`**: works as before, in the old model, as the program still takes a session's words (`start`, `serve`, `connect`, `end` with a session's socket); but the first connection of a 0.1.3 Zutto of the same kind ends those sessions, once (`OldSessions`).
- **A window and a session**: when they share a session protocol version; a feature only one side names is not used.
- **A session and this Mac's agent**: a holder runs the program of the copy that started it, also after a newer agent took the catalog over and adopted it, and speaks what that program speaks. From 0.1.4 the agent says which sessions these are (`outdated` in `facts`) and starts them again under its own program when the Zutto on its Mac asks (`restart` with `outdated`, see "Sessions from before an update" in `architecture.md`); an agent before 0.1.4 says none, and is not asked.
- **Updates**: Sparkle is in the app from 0.1.2 (see "Updates" in `architecture.md`); 0.1.1 and before are updated by hand.

## Releases

| Release | Zutto build number | Zutto Agent build number | Catalog (min) | Session (min), features | Catalog file format, layout version | Least Linux agent | Linux |
|---|---|---|---|---|---|---|---|
| 0.1 | 2 | 1 | 1 (1) | 1 (1), `paint-2` `host-shell-1` `watch-1` | 1, 2 | none | `zutto-session` holds one tab's session, the old model; not in the release, built from source |
| 0.1.1 | 3 | 2 | 1 (1) | 1 (1), the same | 1, 2 | none | the same; in each release from here, x86_64 and aarch64 |
| 0.1.2 | 4 | 3 | 1 (1) | 1 (1), the same | 1, 2 | none | the same |
| 0.1.3 | 7 | 6 | 1 (1) | 1 (1), the same | 1, 2 | 5 | `zutto-session` is the Linux agent; its first start ends the old model's sessions once |
| 0.1.4 | 8 | 7 | 2 (2) | 1 (1), the same | 2, 2 | 7 | the same; a Zutto and an agent before 0.1.4 are refused by this one, and it by them |
| 0.1.5 | 9 | 8 | 2 (2) | 1 (1), the same | 2, 2 | 7 | the same |
| 0.1.6 | 10 | 10 | 4 (4) | 1 (1), the same | 3, 2 | 10 | the same; a Zutto and an agent before 0.1.6 are refused by this one, and it by them |
| 0.1.7 | 11 | 11 | 4 (4) | 1 (1), the same | 3, 2 | 10 | the same |
| 0.1.8 | 12 | 12 | 4 (4) | 1 (1), the same | 3, 2 | 10 | the same |

`watch-1` is said by a session and by a watcher, not by a window. The least macOS is 27.0 in every release. The build numbers 0.1.3 skips (Zutto 5 and 6, Zutto Agent 4 and 5) were steps of one feature, numbered once per PR before the rule above; no release has them. Zutto Agent 9 with catalog version 3 was a step of 0.1.6, whose folders had an order of their own; no release has it either, and its file, format 3 without `order`, is read by 10, while 9 reads 10's and drops the order and the folders' own folders at its next commit.
