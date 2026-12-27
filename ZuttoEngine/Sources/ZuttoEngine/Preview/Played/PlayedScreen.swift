//
//  PlayedScreen.swift
//  ZuttoEngine
//

#if DEBUG

/// What a made-up terminal shows: a recorded screen, drawn whole for whatever grid
/// it is asked for, with what was typed since. Everything in it is made up.
nonisolated struct PlayedScreen {
    /// A piece of a row with its colours, as the numbers of an SGR sequence.
    private struct Piece {
        var text: String
        var style = ""
    }

    private typealias Row = [Piece]

    private let kind: PreviewScreen

    /// What stands at the prompt, or in the message box.
    private var typed = ""

    /// What was entered before, in order.
    private var entered: [String] = []

    init(_ kind: PreviewScreen) {
        self.kind = kind
    }

    /// Takes what was typed: text is added, Backspace takes a character back, and
    /// Return enters the line. Whatever else a key sends is passed over.
    mutating func type(_ bytes: ArraySlice<UInt8>) {
        // A key's escape sequence, as an arrow's, is no text.
        guard bytes.first != 0x1B || bytes.count == 1 else {
            return
        }

        for character in String(decoding: bytes, as: UTF8.self) {
            switch character {
            case "\r", "\n":
                entered.append(typed)
                typed = ""

            case "\u{7F}", "\u{08}":
                if !typed.isEmpty {
                    typed.removeLast()
                }

            // Control-C and Control-U empty the line.
            case "\u{03}", "\u{15}":
                typed = ""

            default:
                if character.unicodeScalars.allSatisfy({ $0.value >= 0x20 }) {
                    typed.append(character)
                }
            }
        }
    }

    /// The whole screen for a grid, from an empty one.
    func drawn(cols: Int, rows: Int) -> [UInt8] {
        let cols = max(cols, 2)
        let rows = max(rows, 1)

        switch kind {
        case .shell: return Array(shell(cols: cols, rows: rows).utf8)
        case .claudeCode: return Array(claudeCode(cols: cols, rows: rows).utf8)
        }
    }

    // MARK: A shell

    private static let prompt: Row = [
        Piece(text: "kim@workshop", style: "1;32"),
        Piece(text: ":"),
        Piece(text: "~/storefront", style: "1;34"),
        Piece(text: " (main)", style: "33"),
        Piece(text: " $ "),
    ]

    private static func command(_ text: String) -> Row {
        prompt + [Piece(text: text)]
    }

    private static let shellRows: [Row] = [
        command("git status -sb"),
        [Piece(text: "## "), Piece(text: "main", style: "32"), Piece(text: "..."), Piece(text: "origin/main", style: "31"), Piece(text: " [ahead "), Piece(text: "2", style: "32"), Piece(text: "]")],
        [Piece(text: " M", style: "31"), Piece(text: " src/cart/checkout.ts")],
        [Piece(text: " M", style: "31"), Piece(text: " src/cart/totals.test.ts")],
        [Piece(text: "??", style: "31"), Piece(text: " notes/pricing.md")],
        command("npm test"),
        [],
        [Piece(text: "> storefront@2.4.0 test", style: "2")],
        [Piece(text: "> vitest run", style: "2")],
        [],
        [Piece(text: " ✓", style: "32"), Piece(text: " src/cart/totals.test.ts "), Piece(text: "(18)", style: "2")],
        [Piece(text: " ✗", style: "31"), Piece(text: " src/cart/checkout.test.ts "), Piece(text: "(24)", style: "2")],
        [Piece(text: "   × applies a coupon once", style: "31")],
        [Piece(text: "     expected 90 to be 81", style: "2")],
        [],
        [Piece(text: " Tests  ", style: "2"), Piece(text: "1 failed", style: "1;31"), Piece(text: " | "), Piece(text: "41 passed", style: "1;32"), Piece(text: " (42)", style: "2")],
        [],
        command("ls"),
        [Piece(text: "README.md  "), Piece(text: "docs", style: "1;34"), Piece(text: "  "), Piece(text: "notes", style: "1;34"), Piece(text: "  package.json  "), Piece(text: "src", style: "1;34")],
    ]

    private func shell(cols: Int, rows: Int) -> String {
        var all = Self.shellRows

        // A made-up shell runs nothing.
        for line in entered {
            all.append(Self.command(line))

            if let word = line.split(separator: " ").first {
                all.append([Piece(text: "zsh: command not found: \(word)")])
            }
        }

        all.append(Self.command(typed))

        let shown = Array(all.suffix(rows))
        let last = shown.last.map(Self.width) ?? 0

        return Self.cleared + Self.painted(shown, from: 1, cols: cols) + Self.cursor(row: shown.count, column: min(last + 1, cols))
    }

    // MARK: Claude Code

    private static let orange = "38;5;208"
    // White on a dark green and a dark red, which read on a light and on a dark screen.
    // The white is the colour cube's: the bright white of the 16 is a grey on a light
    // screen.
    private static let added = "38;5;231;48;5;22"
    private static let removed = "38;5;231;48;5;52"

    private static let said: [Row] = [
        [Piece(text: "> ", style: "2"), Piece(text: "the coupon is applied twice, fix it")],
        [],
        [Piece(text: "● "), Piece(text: "I'll look at how the cart applies it.")],
        [],
        [Piece(text: "● ", style: "32"), Piece(text: "Read", style: "1"), Piece(text: "(src/cart/checkout.ts)")],
        [Piece(text: "  ⎿  Read 212 lines", style: "2")],
        [],
        [Piece(text: "● ", style: "32"), Piece(text: "Update", style: "1"), Piece(text: "(src/cart/checkout.ts)")],
        [Piece(text: "  ⎿  Updated with 3 additions and 1 removal", style: "2")],
        [Piece(text: "  41    const total = subtotal(cart)", style: "2")],
        [Piece(text: "  42 -  return applyCoupon(total, cart.coupon)", style: removed)],
        [Piece(text: "  42 +  if (cart.couponApplied) return total", style: added)],
        [Piece(text: "  43 +  cart.couponApplied = true", style: added)],
        [Piece(text: "  44 +  return applyCoupon(total, cart.coupon)", style: added)],
        [],
        [Piece(text: "● ", style: "32"), Piece(text: "Bash", style: "1"), Piece(text: "(npm test)")],
        [Piece(text: "  ⎿  Tests  42 passed (42)", style: "2")],
        [],
        [Piece(text: "● "), Piece(text: "The coupon is applied once now.")],
    ]

    private func claudeCode(cols: Int, rows: Int) -> String {
        let inside = max(cols - 4, 1)

        var all: [Row] = [
            Self.boxed("", in: cols, edge: "╭─╮", style: Self.orange),
            Self.boxed("✻ Welcome to Claude Code", in: cols, style: Self.orange),
            Self.boxed("  /help for help", in: cols, style: Self.orange, dim: true),
            Self.boxed("  cwd: /home/kim/work/storefront", in: cols, style: Self.orange, dim: true),
            Self.boxed("", in: cols, edge: "╰─╯", style: Self.orange),
            [],
        ]

        all += Self.said

        for line in entered {
            all += [[], [Piece(text: "> ", style: "2"), Piece(text: line)], [], [Piece(text: "✻ Thinking…", style: Self.orange)]]
        }

        // The box for a message and the line under it stand at the bottom, and what
        // was said scrolls above them. A grid too low for the box shows it alone.
        let below = min(4, rows)
        let above = Array(all.suffix(rows - below))
        let shown = String(typed.suffix(max(inside - 2, 0)))

        let box: [Row] = [
            Self.boxed("", in: cols, edge: "╭─╮", style: "2"),
            Self.boxed("> " + shown, in: cols, style: "2"),
            Self.boxed("", in: cols, edge: "╰─╯", style: "2"),
            [Piece(text: "  ? for shortcuts", style: "2")],
        ]

        let top = above.count + 1
        let bottom = Array(box.prefix(below))

        return Self.cleared
            + Self.painted(above, from: 1, cols: cols)
            + Self.painted(bottom, from: top, cols: cols)
            + Self.cursor(row: min(top + 1, rows), column: min(shown.count + 5, cols))
    }

    /// A row inside a box as wide as the grid, or one of its edges.
    ///
    /// - Parameter edge: The left corner, the line and the right corner of an
    ///   edge; `nil` for a row with text between the sides.
    private static func boxed(_ text: String, in cols: Int, edge: String? = nil, style: String, dim: Bool = false) -> Row {
        let inside = max(cols - 2, 0)

        if let edge, let left = edge.first, let right = edge.last, let line = edge.dropFirst().first {
            return [Piece(text: String(left) + String(repeating: line, count: inside) + String(right), style: style)]
        }

        let cut = String(text.prefix(max(inside - 2, 0)))
        let padding = String(repeating: " ", count: max(inside - 1 - cut.count, 0))

        return [
            Piece(text: "│ ", style: style),
            Piece(text: cut, style: dim ? "2" : ""),
            Piece(text: padding),
            Piece(text: "│", style: style),
        ]
    }

    // MARK: Drawing

    /// Empties the screen and what is above it, with the cursor at home.
    /// The cursor stands still: a UI test waits for every animation to end, up to a minute at each step, and
    /// one that blinks never does.
    private static let cleared = "\u{1B}[0m\u{1B}[H\u{1B}[2J\u{1B}[3J\u{1B}[2 q"

    private static func cursor(row: Int, column: Int) -> String {
        "\u{1B}[\(max(row, 1));\(max(column, 1))H"
    }

    private static func width(_ row: Row) -> Int {
        row.reduce(0) { $0 + $1.text.count }
    }

    /// The rows from one row of the screen down, each cut to the grid's width.
    private static func painted(_ rows: [Row], from first: Int, cols: Int) -> String {
        var text = ""

        for (index, row) in rows.enumerated() {
            var left = cols

            text += cursor(row: first + index, column: 1)

            for piece in row where left > 0 {
                var cut = String(piece.text.prefix(left))

                // A row with a background of its own has it to the grid's edge.
                if piece.style.contains("48;"), row.count == 1 {
                    cut += String(repeating: " ", count: left - cut.count)
                }

                left -= cut.count
                text += piece.style.isEmpty ? cut : "\u{1B}[\(piece.style)m\(cut)\u{1B}[0m"
            }
        }

        return text
    }
}

#endif
