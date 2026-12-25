What a machine's list says, the same on a Mac and on a phone.

`events.jsonl` is what a machine's agent tells, line by line as it sends them: a snapshot of its catalog with what the programs in its
sessions report and their titles, and then what runs in them. `listing.txt` is what a Zutto shows of that for a machine called
"Attic": each folder, workspace and tab on a line, in the list's order, with what it is called, its signal, how many of its tabs need
the person and whether Claude Code runs in it.

A workspace's icon is one of the SF Symbols the shared library lists (`WorkspaceIconChoice`), which both have from there. A name that
is not among them is no icon to either: the catalog has one such, and one colour neither knows.

Two tests hold their code to these files: the engine's (`ListingTests`), and the Mac app's (`ZuttoTests/Catalog/ListingTests.swift`),
which takes the same lines through the Mac's window state. When one of them has to change, the other says the same again or its test
fails.
