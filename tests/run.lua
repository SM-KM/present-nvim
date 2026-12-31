-- nvim --headless -u NONE -l tests/run.lua
vim.opt.rtp:prepend(vim.fn.getcwd())
vim.cmd("runtime plugin/present.lua")
vim.o.columns, vim.o.lines = 100, 30

local parser = require("present.parser")
local present = require("present")
local failed = 0

local function test(name, fn)
  local ok, err = pcall(fn)
  pcall(present.stop)
  if not ok then
    failed = failed + 1
  end
  io.write(ok and "ok   " or "FAIL ", name, ok and "" or "\n     " .. tostring(err), "\n")
end

local function eq(expected, actual)
  assert(vim.deep_equal(expected, actual), "expected " .. vim.inspect(expected) .. ", got " .. vim.inspect(actual))
end

local function titles(slides)
  return vim.tbl_map(function(s)
    return s.title
  end, slides)
end

local function open(lines)
  vim.cmd("enew!")
  vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
  vim.cmd("PresentStart")
end

local function body()
  return vim.api.nvim_buf_get_lines(0, 0, -1, false)
end

local deck = { "# One", "", "a", "", "---", "", "## Two", "", "b", "", "---", "", "## Three" }

test("splits on rules and lifts titles", function()
  local slides = parser.parse(deck)
  eq({ "One", "Two", "Three" }, titles(slides))
  eq({ "a" }, slides[1].body)
  eq(7, slides[2].line)
end)

test("splits on headings without rules", function()
  eq({ "One", "Two" }, titles(parser.parse({ "# One", "### sub", "## Two" })))
end)

test("ignores separators inside code fences", function()
  local slides = parser.parse({ "# A", "````md", "```", "", "---", "# no", "````" })
  eq(1, #slides)
  eq(6, #slides[1].body)
end)

test("skips front matter and empty slides", function()
  eq({ "A" }, titles(parser.parse({ "---", "title: x", "---", "", "# A", "", "---", "", "---" })))
end)

test("keeps setext underlines", function()
  eq(1, #parser.parse({ "Heading", "---", "text" }))
end)

test("plain strips inline markdown", function()
  eq("a b c link snake_case", parser.plain("**a** `b` *c* [link](url) snake_case"))
end)

test("moves between slides and clamps", function()
  open(deck)
  eq(1, present.status().index)
  vim.cmd("PresentNext")
  eq({ "b" }, body())
  vim.cmd("5PresentNext")
  eq(3, present.status().index)
  vim.cmd("2PresentPrev")
  eq(1, present.status().index)
  vim.cmd("PresentLast")
  eq(3, present.status().index)
  vim.cmd("PresentFirst")
  vim.cmd("PresentGoto 2")
  eq(2, present.status().index)
end)

test("keymaps drive the deck", function()
  open(deck)
  local function press(keys)
    vim.api.nvim_feedkeys(vim.keycode(keys), "xt", false)
  end
  press("<Space>")
  eq(2, present.status().index)
  press("p")
  eq(1, present.status().index)
  press("3G")
  eq(3, present.status().index)
  press("gg")
  press("t")
  press("j<CR>")
  eq(2, present.status().index)
  press("?")
  press("q")
  eq(2, present.status().index)
  press("q")
  eq(nil, present.status())
end)

test("stop restores windows and cursor", function()
  vim.o.termguicolors = true
  local cursor = vim.o.guicursor
  local windows = #vim.api.nvim_list_wins()
  open(deck)
  vim.cmd("PresentStop")
  eq(windows, #vim.api.nvim_list_wins())
  eq(cursor, vim.o.guicursor)
end)

test("closing the slide window stops everything", function()
  local windows = #vim.api.nvim_list_wins()
  open(deck)
  vim.cmd("close")
  vim.wait(200, function()
    return present.status() == nil
  end)
  eq(windows, #vim.api.nvim_list_wins())
end)

test("a popup survives replacing another", function()
  open(deck)
  present.toc()
  present.help()
  vim.wait(50)
  assert(vim.api.nvim_win_get_config(0).title, "help popup was closed")
end)

test("starts from the cursor with !", function()
  open(deck)
  present.stop()
  vim.api.nvim_win_set_cursor(0, { 9, 0 })
  vim.cmd("PresentStart!")
  eq(2, present.status().index)
end)

test("reload picks up edits", function()
  open(deck)
  present.stop()
  local source = vim.api.nvim_get_current_buf()
  vim.cmd("PresentStart")
  vim.api.nvim_buf_set_lines(source, 2, 3, false, { "changed" })
  vim.cmd("PresentReload")
  eq({ "changed" }, body())
end)

test("presents a file path", function()
  vim.cmd("PresentStart examples/demo.md")
  eq("present-nvim", present.status().title)
  eq(6, present.status().total)
end)

test("survives a tiny editor", function()
  vim.o.columns, vim.o.lines = 20, 6
  open(deck)
  present.toc()
  vim.cmd("PresentNext")
  vim.o.columns, vim.o.lines = 100, 30
end)

os.exit(failed == 0 and 0 or 1)
