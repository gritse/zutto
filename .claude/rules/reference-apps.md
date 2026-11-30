# Reference apps

To learn how one of these apps does something, read its source in a local clone. Do not use web search, web fetch or `gh api` for it.

| App                        | Repository                                 |
| -------------------------- | ------------------------------------------ |
| herdr (TUI)                | https://github.com/herdrdev/herdr.git      |
| herdr-app (GUI, herdr 2)   | https://github.com/herdrdev/herdr-app.git  |
| herdr-core (server, `hc`)  | https://github.com/herdrdev/herdr-core.git |
| Ghostty                    | https://github.com/ghostty-org/ghostty.git |
| Tecolot                    | https://github.com/migueldeicaza/Tecolot.git |

- Reuse a clone that is already there. Otherwise clone into a scratch directory, `${TMPDIR:-/tmp}/hangar-ref/<name>`, with `git clone --depth 1`.
- Read only. Do not build, run or install anything from these repositories.
- When a finding goes into an issue or a doc, cite the file, the line and the commit (`git rev-parse --short HEAD`), as in "`AppDelegate.swift` 415–431 at `70cee58`".
