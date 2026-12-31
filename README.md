<img src="assets/icon.svg" width="64" height="64" alt="">

# present-nvim

Present simple markdown slides inside Neovim. No dependencies, Neovim 0.10+.

Created in [T3 Code](https://t3.codes).

## Install

With lazy.nvim:

```lua
{ "SM-KM/present-nvim" }
```

Try it without installing:

```sh
nvim --clean --cmd "set rtp^=." examples/demo.md +PresentStart
```

## Writing slides

Separate slides with `---` on its own line, after a blank line:

```markdown
# First slide

Some text.

---

## Second slide

- a list
```

A file with no `---` separators is split at every `#` and `##` heading instead.
The heading that opens a slide is shown as its centered title; a slide with only
a heading becomes a section break. YAML front matter is skipped, and anything
inside fenced code blocks never splits a slide.

## Commands

| Command                | Does                                               |
| ---------------------- | -------------------------------------------------- |
| `:PresentStart [file]` | Present a file, or the current buffer              |
| `:PresentStart!`       | Present the current buffer from the cursor's slide |
| `:PresentStop`         | Close the presentation                             |
| `:[count]PresentNext`  | Go forward                                         |
| `:[count]PresentPrev`  | Go back                                            |
| `:PresentFirst`        | First slide                                        |
| `:PresentLast`         | Last slide                                         |
| `:PresentGoto {n}`     | Slide number `n`                                   |
| `:PresentToc`          | Pick a slide from a list                           |
| `:PresentReload`       | Re-read the source, staying on the same slide      |
| `:PresentHelp`         | Show the keys                                      |

## Keys while presenting

| Keys                             | Action                     |
| -------------------------------- | -------------------------- |
| `n` `l` `Space` `→` `PageDown`   | Next (takes a count)       |
| `p` `h` `Backspace` `←` `PageUp` | Previous (takes a count)   |
| `gg` `Home`                      | First                      |
| `G` `End`                        | Last, or `{count}G` to jump |
| `t`                              | Table of contents          |
| `r`                              | Reload                     |
| `?`                              | Help                       |
| `q` `Esc`                        | Quit                       |

`j`, `k`, `Ctrl-d` and `Ctrl-u` still scroll a slide that is too tall.

## Configuration

`setup` is optional. These are the defaults:

```lua
require("present").setup({
  separator = "auto", -- "auto" | "rule" (`---`) | "heading" (`#`, `##`)
  width = 80,         -- widest the slide text gets, in columns
  wrap = true,
  hide_cursor = true, -- needs 'termguicolors'
  footer = true,      -- progress bar, file name and slide number
  keymaps = {         -- each entry replaces that action's keys
    next = { "n", "l", "<Space>", "<Right>", "<PageDown>" },
    prev = { "p", "h", "<BS>", "<Left>", "<PageUp>" },
    first = { "gg", "<Home>" },
    last = { "G", "<End>" },
    toc = { "t" },
    reload = { "r" },
    help = { "?" },
    quit = { "q", "<Esc>" },
  },
})
```

Colors come from your colorscheme. Override `PresentNormal`, `PresentTitle`,
`PresentRule` or `PresentFooter` to change them.

## Tests

```sh
nvim --headless -u NONE -l tests/run.lua
```
