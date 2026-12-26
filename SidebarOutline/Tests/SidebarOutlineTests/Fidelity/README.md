# The outline against a sidebar's `List`

What a sidebar's SwiftUI `List` draws and does on macOS 27.2.1, measured in Zutto 0.1.6 and in the demo, and what the outline does instead. The numbers in `Rows/`, in `OutlineCoordinator+SetUp.swift` and in `OutlineView.swift` come from here. All lengths are in points, on a display of 2 pixels a point.

## How to repeat it

`SidebarOutlineDemo` shows the same rows in either list: `-list YES` for the `List`, `-list NO` for the outline, `-content looks` for a row of every kind, `mixed` for the drags, `long` for scrolling, `-bar YES` for a bar below the rows. Start it once with each at the same place of the screen, take a picture of the sidebar, and compare the pictures pixel by pixel. The sidebar lets the desktop through, so a window that has moved compares badly.

`FidelityTests` compares the places of the rows with those of a real `List` at every run of the tests, at the sidebar's icon size the Mac is set to and no other.

A pixel differs when one of its colours is off by more than 8 of 255. The scroller is left out. The aim is every edge within half a point, the same height for every row, at most 0.5 % of the pixels, and no patch over 4 × 4 points without its cause below.

## The outline view

| | |
|---|---|
| style, row size style | `sourceList`, `default` |
| space between cells | 3 × 0 |
| indentation of a level | 12, from the outline's own column, which does not resize for it |
| group rows | do not float |
| row heights | each row's view's own, at least 24, 32 and 40 at the sidebar's icon sizes small, medium and large. The `List` has AppKit measure them (`usesAutomaticRowHeights`); the outline says them itself, and they are the same |

At medium a header is 36 high, a workspace and a folder 33, and a header has 13 above it, which AppKit adds for a group's row and which is no part of the row's height. The content begins at 25 on the first level and 37 on the second, and ends 16 before the row's end; a header's begins at 14 and ends 2 before. A folder's arrow is 13 wide, from 12. It is 0, 0.5 and 2 below where AppKit puts it, at small, medium and large (`frameOfOutlineCell(atRow:)`).

## A row

| | small | medium | large |
|---|---|---|---|
| text style | subheadline, 11 | body, 13 | title 3, 15 |
| width of the icon's column | 22 | 26 | 28 |

- 4 between icon and title, 4 above and below the text.
- The icon is at the large scale and medium weight, in the middle of the title's capital letters. A symbol's own capitals are first rounded to a pixel.
- The icon has the accent colour. What is `.secondary` in it is black at 0.5 with `plusDarker`, or white at 0.4 with `plusLighter` in the dark. In a window that is not active it is 0.4 and 0.3.
- The title is semibold in a selected row and in one that takes a drop. In a window that is not active it is `.secondary`.
- The badge is `.caption` and `.secondary`, `.tertiary` in a window that is not active, 10 after the title and 4 before the end.
- A header's text is subheadline, semibold and `.tertiary`, at every icon size.
- On the accent colour, under a drop, the text is white and the icon's grey white at 0.7.

## A header's arrow and buttons

In the `List` they show while AppKit shows the header's arrow: with the pointer on the header's row, 10 in from either edge, in the active window. AppKit's arrow is a button 15 wide that ends 10 before the row's end, with `chevron.down` in it, 9.5 wide and 5.5 high as it is drawn, grey (`secondaryLabelColor`); it points to the side while the group is collapsed. The buttons are 8 apart, 8 after the header's text, which makes room for them, and end 3 before the arrow. They are grey as the header's text, `.secondary` while pressed, and look the same under the pointer. They are in the accessibility tree only while they show.

The outline draws the arrow itself, in the header's row and at the same place (`OutlineHeaderArrow`: `chevron.down` at 11 points and semibold, which has the same box to the pixel), and shows it and the buttons by where the pointer is (`OutlineView.followPointer`). AppKit's own arrow is there and shows nothing (`OutlineNoArrow`).

## The buttons of other rows

The `List` has none: only a section has actions. In the outline any row can have them (`rowActions`), by the same rule as a header's and drawn as those are, at every icon size, but anywhere on the row, to its edges, as a click there is the row's. They end 4 before the row's end, where the badge ends, and are in the middle of the title's capital letters; the title ends 4 before them, as an icon has some room of its own around it. The badge is not drawn meanwhile (`OutlineRowLayout`, `OutlineBadge`), and nothing in the row moves.

## What is dropped on it

A tab from the strip lands anywhere on a workspace's row, margins included. The whole row is drawn in the accent colour then, and the icon, which has that colour, cannot be seen. Folders, headers, the selected workspace and the empty space take none and show nothing. A collapsed folder expands under a resting tab all the same, and the list scrolls at its edges. SwiftUI puts a dragged value on the pasteboard as plain data under its type's identifier, in lower case however the type is declared; a `Codable` one is there as JSON, also out of a `dragContainer` and with `.visibility(.ownProcess)`. A tab lands where it is let go also when rows come and go meanwhile. The `List` moves its rows under the tab then; the outline's wait until it is dropped or has left.

## What it does

- A row is selected as the mouse button comes up, not as it goes down.
- A right click opens the menu of the row under the pointer and draws a ring around it, whatever its kind, and the selection stays. AppKit draws the ring only for a menu that is the outline's: a `.contextMenu` in a row opens without a ring.
- The list does not scroll to a selection made elsewhere.
- A click beside the rows leaves the selection.
- When a row above the visible ones comes or goes, the list stays scrolled as far as it was: what is seen moves by that row's height.
- A folder that a drag opened by resting on it stays open, and one that takes a drop while it is collapsed opens.
- A click on the arrow, and a drag that rests, slide the rows for a quarter of a second. Nothing else is animated: not a click on a folder's name, not a drop, not rows that come and go.
- Collapsing a header leaves the folders in it as they were. A click with ⌥ on the arrow, or on a header's name, collapses or expands them with it.
- A click on a header's name collapses or expands the group, sliding as its arrow does.
- The keyboard stays where it is, whatever is clicked, dragged or renamed, as Zutto's own `List` refuses it: arrows, Return and letters do nothing in the sidebar. Only VoiceOver and Full Keyboard Access can give it to a folder's arrow, and the selection is drawn in the accent colour then.
- A press on a header's arrow does nothing when a row comes or goes before the button is up. AppKit loses it, in both lists, and only a header's: a folder's arrow takes every press.
- What is dragged is the icon and the title alone, without a background.
- VoiceOver is told that the list is “Sidebar”, which the outline is handed, and that a header and a folder are headings that can be pressed.

AppKit logs “Application performed a reentrant operation in its NSTableView delegate” once at a launch with a long list. It does so for the `List` as well, from its own measuring of the rows.

## What differs

In light and dark, active and not, at every icon size, every row has the same place and height. At most 0.03 % of the pixels differ, none at all in a window that is not active, 0.15 % in the dark with an orange accent, and 0.19 % with increased contrast.

- **The arrow of a folder with a count and a dot** is 0.5, 1 and 2.5 points higher in the `List`, at small, medium and large, than those of the other folders. In the outline all are where the others are.
- **A folder's grey icon in the dark with another accent colour**: the `List` makes the grey a little lighter or darker by the accent, by at most 17 of 255 with orange. The outline has the default's.
- **A folder's icon with increased contrast** is a little blue in the `List` and grey here.
- **A bar below the rows**: the `List` lets the rows show through it faintly, and draws a line at its top. The outline ends at the bar, and draws the same line while there are more rows further down, as the `List` does (`barBelow`).
- **A popover** beside a row is 1 point lower, and one beside an icon at most 1.5. A `.popover` on an icon in the `List` hands its content the icon's font, scale and colours, and the outline does the same (`OutlinePopoverContent`): 0.05 % of the pixels differ.
- **The scroller's knob** is a few points longer in the `List` until its last rows have been seen: it only guesses their height.
- **A header's arrow** is the outline's own drawing, and no element of the accessibility tree: VoiceOver collapses and expands a group by pressing its header, as before. In the `List` the arrow is a disclosure triangle there while it shows. Its grey may differ a little from AppKit's.
- **The progress wheel** is at another moment in each picture.
- **A click with ⌘ on the selected row** takes the selection away in the `List`, and Zutto's window is empty then. The outline keeps it.
- **VoiceOver's menu of a row** (VO-Shift-M) is the row's own. In the `List` it is the selected workspace's, from a folder's row too.
