# Tests come with the change

A new feature or a fix usually comes with its tests, in the same change:

- **Unit tests** for its rules. A fix has a test that fails without it.
- **A UI test** for the way a person takes through it.

Leave one out only for a reason, as for a change of looks alone, and say so when the work is handed over.

- A rule that sits in a view, where no test reaches it, is moved to a value, the State or the reducer first.
- UI tests use XCUITest and run on made-up data, never on a real machine or a person's own workspaces: the app for iOS has them in `ZuttoMobileUITests/`, each started with `XCUIApplication.launched(on:)`. What a connection does to the app, one that is cut, frozen or refused, and what the next run has of a message that was on its way as the app ended, is tested on a real one, to an sshd and an agent that `ZuttoEngine/Tools/test-app.sh` starts for the tests alone (`*LiveUITests`). The walks through the screens turned and with the largest text (`RoomUITests`) are slow, and run in `check.sh` alone, or with `TEST_RUNNER_ZUTTO_ROOM=1`: run them when a screen's layout changes. There are few of them, for the main ways through the app, as they are slow and break with the looks: what a rule does is a unit test's.

How unit tests are written is in `architecture.md` ("Tests"), and where they are in `project-structure.md`.
