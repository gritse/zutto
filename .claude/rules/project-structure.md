# Project structure

## One view per file

Every view gets its own file, named after the type. This covers SwiftUI views, shapes, `NSViewRepresentable` wrappers and `NSView` subclasses. Do not put a second view in an existing view's file, even a small private helper.

Model types follow the same rule: one type per file.

## Feature folders

Files that belong to one logical group live in a folder named after it, under `Hangar/`. A feature's model and store types go in the same folder as its views.

```
Hangar/
├── HangarApp.swift
├── WindowView.swift
├── Config.swift
├── Workspaces/     workspace list: model, state, action, reducer, store, views
└── Terminal/       terminal view, its SwiftUI host and helpers
```

The store pieces of a feature (see `architecture.md`) are named after the feature and each gets its own file:

```
Workspaces/
├── Workspace.swift            model
├── WorkspacesState.swift
├── WorkspacesAction.swift
├── WorkspacesEffect.swift     once the feature has side effects
├── WorkspacesReducer.swift
├── WorkspacesStore.swift
├── WorkspaceSidebar.swift     views
├── WorkspaceRow.swift
└── WorkspaceView.swift
```

App-level files with no group of their own stay at the root of `Hangar/`. Give one a folder once a second related file appears.

Create a new file directly in the folder it belongs to. When a new feature starts, create its folder with the first file.

The Xcode project uses a folder-synced group, so adding, moving or deleting files on disk is enough; the project file needs no edit.
