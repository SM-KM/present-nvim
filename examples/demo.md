# present-nvim

Markdown slides, inside Neovim.

---

## Moving around

- `n` / `Space` / `→` for the next slide
- `p` / `Backspace` / `←` for the previous one
- `gg` and `G` for the first and last
- `3G` jumps to slide 3

---

## Finding your place

Press `t` for the table of contents, then `Enter` on a slide.

Press `?` to see every key.

---

## Code blocks

```lua
local function greet(name)
  print("hello, " .. name)
end

greet("world")
```

---

## Formatting

> Quotes, **bold**, *italic* and `inline code` are highlighted.

| Command          | Does                  |
| ---------------- | --------------------- |
| `:PresentStart`  | Start presenting      |
| `:PresentReload` | Pick up your edits    |

---

# Thank you
