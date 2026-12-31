local parser = require("present.parser")

local M = {}

---@class present.Config
M.config = {
  separator = "auto", -- "auto" | "rule" (`---`) | "heading" (`#`, `##`)
  width = 80, -- widest the slide text gets, in columns
  wrap = true,
  hide_cursor = true, -- needs 'termguicolors'
  footer = true,
  keymaps = {
    next = { "n", "l", "<Space>", "<Right>", "<PageDown>" },
    prev = { "p", "h", "<BS>", "<Left>", "<PageUp>" },
    first = { "gg", "<Home>" },
    last = { "G", "<End>" }, -- with a count, `5G` goes to slide 5
    toc = { "t" },
    reload = { "r" },
    help = { "?" },
    quit = { "q", "<Esc>" },
  },
}

-- The running presentation, or nil.
local state

local ns = vim.api.nvim_create_namespace("present")

local function notify(message, level)
  vim.notify("present: " .. message, level or vim.log.levels.WARN)
end

local function running()
  if not state then
    notify("no presentation running, start one with :PresentStart")
  end
  return state ~= nil
end

local function set_highlights()
  local links = {
    PresentNormal = "Normal",
    PresentTitle = "Title",
    PresentRule = "WinSeparator",
    PresentFooter = "Comment",
  }
  for name, target in pairs(links) do
    vim.api.nvim_set_hl(0, name, { link = target, default = true })
  end
  vim.api.nvim_set_hl(0, "PresentCursor", { blend = 100, nocombine = true })
end

local function set_lines(buf, lines)
  vim.bo[buf].modifiable = true
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false
end

local function scratch_buf()
  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].modifiable = false
  return buf
end

local function open_win(buf, config, enter)
  config.relative = "editor"
  config.style = "minimal"
  config.border = config.border or "none"
  local win = vim.api.nvim_open_win(buf, enter or false, config)
  vim.wo[win].winhighlight = "Normal:PresentNormal,NormalFloat:PresentNormal,FloatBorder:PresentRule"
  return win
end

--- Where everything goes, given the current editor size.
local function layout()
  local columns = vim.o.columns
  local lines = math.max(vim.o.lines - vim.o.cmdheight, 1)
  local width = math.max(math.min(M.config.width, columns - 4), 1)
  return {
    columns = columns,
    lines = lines,
    width = width,
    col = math.max(math.floor((columns - width) / 2), 0),
  }
end

local function place(win, row, col, width, height)
  vim.api.nvim_win_set_config(win, {
    relative = "editor",
    row = math.max(row, 0),
    col = col,
    width = math.max(width, 1),
    height = math.max(height, 1),
  })
end

local function centered(text, width)
  return string.rep(" ", math.max(math.floor((width - vim.fn.strdisplaywidth(text)) / 2), 0)) .. text
end

local function highlight_line(buf, row, group)
  vim.api.nvim_buf_set_extmark(buf, ns, row, 0, { end_row = row + 1, hl_group = group })
end

local function footer_line(width)
  local count = ("%d / %d"):format(state.index, #state.slides)
  local name = "  " .. state.name
  local gap = width - vim.fn.strdisplaywidth(name) - #count - 2
  if gap < 1 then
    name, gap = "", math.max(width - #count - 2, 0)
  end
  return name .. string.rep(" ", gap) .. count .. "  "
end

local function render()
  local slide = state.slides[state.index]
  local at = layout()
  local title = parser.plain(slide.title)
  local empty = #slide.body == 0

  -- Body first: its wrapped height decides the vertical position.
  set_lines(state.buf.body, slide.body)
  local top = title ~= "" and 4 or 1
  local room = math.max(at.lines - top - 2, 1)
  place(state.win.body, top, at.col, at.width, room)
  vim.api.nvim_win_call(state.win.body, function()
    vim.fn.winrestview({ topline = 1, lnum = 1, col = 0 })
  end)
  local used = math.min(vim.api.nvim_win_text_height(state.win.body, {}).all, room)
  place(state.win.body, top + math.floor((room - used) / 2), at.col, at.width, used)

  -- A slide with only a heading is a section break: center the title.
  local title_row = empty and math.floor(at.lines / 2) - 1 or 1
  local shown = vim.fn.strcharpart(title, 0, at.columns)
  local rule = string.rep("─", math.min(vim.fn.strdisplaywidth(shown) + 4, at.columns))
  set_lines(state.buf.header, title ~= "" and { centered(shown, at.columns), centered(rule, at.columns) } or { "", "" })
  if title ~= "" then
    highlight_line(state.buf.header, 0, "PresentTitle")
    highlight_line(state.buf.header, 1, "PresentRule")
  end
  place(state.win.header, title_row, 0, at.columns, 2)

  if state.win.footer then
    local progress = math.floor(at.columns * state.index / #state.slides + 0.5)
    set_lines(state.buf.footer, { string.rep("━", progress), footer_line(at.columns) })
    highlight_line(state.buf.footer, 0, "PresentTitle")
    highlight_line(state.buf.footer, 1, "PresentFooter")
    place(state.win.footer, at.lines - 2, 0, at.columns, 2)
  end

  place(state.win.backdrop, 0, 0, at.columns, at.lines)
  vim.cmd("redraw")
end

local function close_popup()
  if state and state.popup and vim.api.nvim_win_is_valid(state.popup) then
    vim.api.nvim_win_close(state.popup, true)
  end
  if state then
    state.popup = nil
  end
end

--- Show a focused list on top of the slide.
local function popup(title, lines, cursor, on_select)
  close_popup()
  local at = layout()
  local width = vim.fn.strdisplaywidth(title) + 2
  for _, line in ipairs(lines) do
    width = math.max(width, vim.fn.strdisplaywidth(line))
  end
  width = math.max(math.min(width + 2, at.columns - 4), 1)
  local height = math.max(math.min(#lines, at.lines - 4), 1)

  local buf = scratch_buf()
  set_lines(buf, lines)
  local win = open_win(buf, {
    row = math.max(math.floor((at.lines - height) / 2) - 1, 0),
    col = math.max(math.floor((at.columns - width) / 2) - 1, 0),
    width = width,
    height = height,
    border = "rounded",
    title = " " .. title .. " ",
    title_pos = "center",
    zindex = 50,
  }, true)
  state.popup = win
  vim.wo[win].cursorline = on_select ~= nil
  vim.api.nvim_win_set_cursor(win, { cursor, 0 })

  local function map(lhs, rhs)
    vim.keymap.set("n", lhs, rhs, { buffer = buf, nowait = true, silent = true })
  end
  local function back()
    close_popup()
    if state then
      vim.api.nvim_set_current_win(state.win.body)
    end
  end
  map("q", back)
  map("<Esc>", back)
  if on_select then
    map("<CR>", function()
      local row = vim.api.nvim_win_get_cursor(win)[1]
      back()
      on_select(row)
    end)
  end
  -- Close only this popup: by the time this runs another may have replaced it.
  vim.api.nvim_create_autocmd("WinLeave", {
    buffer = buf,
    once = true,
    callback = vim.schedule_wrap(function()
      if vim.api.nvim_win_is_valid(win) then
        vim.api.nvim_win_close(win, true)
      end
    end),
  })
end

--- Lines of the source: the buffer if it is loaded (unsaved edits included),
--- the file otherwise.
local function read_source(source)
  local buf = source.buf
  if not buf and source.path then
    local found = vim.fn.bufnr("^" .. vim.fn.fnameescape(source.path) .. "$")
    buf = found ~= -1 and found or nil
  end
  if buf and vim.api.nvim_buf_is_valid(buf) and vim.api.nvim_buf_is_loaded(buf) then
    return vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  end
  if source.path and vim.fn.filereadable(source.path) == 1 then
    return vim.fn.readfile(source.path)
  end
end

--- Go to slide `index`, clamped to the deck.
---@param index integer
function M.goto_slide(index)
  if not running() then
    return
  end
  close_popup()
  state.index = math.max(1, math.min(index, #state.slides))
  vim.api.nvim_set_current_win(state.win.body)
  render()
end

---@param count? integer
function M.next(count)
  if running() then
    M.goto_slide(state.index + (count or 1))
  end
end

---@param count? integer
function M.prev(count)
  if running() then
    M.goto_slide(state.index - (count or 1))
  end
end

function M.first()
  M.goto_slide(1)
end

function M.last()
  if running() then
    M.goto_slide(#state.slides)
  end
end

--- Pick a slide from the table of contents.
function M.toc()
  if not running() then
    return
  end
  local items = {}
  for i, slide in ipairs(state.slides) do
    local title = parser.plain(slide.title)
    if title == "" then
      title = vim.trim(slide.body[1] or "")
    end
    items[i] = (" %2d  %s"):format(i, title)
  end
  popup("Slides", items, state.index, M.goto_slide)
end

function M.help()
  if not running() then
    return
  end
  local actions = {
    { "next", "Next slide" },
    { "prev", "Previous slide" },
    { "first", "First slide" },
    { "last", "Last slide, or slide {count}" },
    { "toc", "Table of contents" },
    { "reload", "Reload from source" },
    { "help", "This help" },
    { "quit", "Quit" },
  }
  local items = {}
  for _, action in ipairs(actions) do
    local keys = table.concat(M.config.keymaps[action[1]] or {}, "  ")
    items[#items + 1] = (" %-36s %s"):format(keys, action[2])
  end
  popup("Keys", items, 1)
end

--- Re-read the source and stay on the same slide number.
function M.reload()
  if not running() then
    return
  end
  local lines = read_source(state.source)
  local slides = lines and parser.parse(lines, M.config.separator) or {}
  if #slides == 0 then
    notify("nothing to reload, keeping the current slides")
    return
  end
  state.slides = slides
  M.goto_slide(state.index)
end

function M.stop()
  if not state then
    return
  end
  local old = state
  close_popup()
  state = nil
  vim.api.nvim_del_augroup_by_id(old.augroup)
  vim.o.ruler = old.ruler
  if old.guicursor then
    vim.o.guicursor = old.guicursor
  end
  for _, win in pairs(old.win) do
    if vim.api.nvim_win_is_valid(win) then
      pcall(vim.api.nvim_win_close, win, true)
    end
  end
  if vim.api.nvim_win_is_valid(old.origin) then
    vim.api.nvim_set_current_win(old.origin)
  end
end

local function hide_cursor()
  if state and M.config.hide_cursor and vim.o.termguicolors and not state.guicursor then
    state.guicursor = vim.o.guicursor
    vim.o.guicursor = "a:PresentCursor/PresentCursor"
  end
end

local function show_cursor()
  if state and state.guicursor then
    vim.o.guicursor = state.guicursor
    state.guicursor = nil
  end
end

local function set_keymaps(buf)
  local actions = {
    next = function()
      M.next(vim.v.count1)
    end,
    prev = function()
      M.prev(vim.v.count1)
    end,
    first = M.first,
    last = function()
      if vim.v.count > 0 then
        M.goto_slide(vim.v.count)
      else
        M.last()
      end
    end,
    toc = M.toc,
    reload = M.reload,
    help = M.help,
    quit = M.stop,
  }
  for action, keys in pairs(M.config.keymaps) do
    for _, lhs in ipairs(actions[action] and keys or {}) do
      vim.keymap.set("n", lhs, actions[action], { buffer = buf, nowait = true, silent = true })
    end
  end
end

local function open_windows()
  local at = layout()
  local base = { row = 0, col = 0, width = at.columns, height = 1, focusable = false }
  local function static(zindex)
    local buf = scratch_buf()
    return buf, open_win(buf, vim.tbl_extend("force", base, { zindex = zindex }))
  end

  state.buf.backdrop, state.win.backdrop = static(40)
  state.buf.header, state.win.header = static(41)
  if M.config.footer then
    state.buf.footer, state.win.footer = static(42)
  end

  local body = scratch_buf()
  state.buf.body = body
  state.win.body = open_win(body, { row = 0, col = at.col, width = at.width, height = 1, zindex = 43 }, true)
  vim.bo[body].filetype = "markdown"
  -- Highlighting is a nicety: carry on without a markdown parser.
  pcall(vim.treesitter.start, body, "markdown")

  local options = vim.wo[state.win.body]
  options.wrap = M.config.wrap
  options.linebreak = true
  options.breakindent = true
  options.conceallevel = 2
  options.concealcursor = "nvic"
  options.foldenable = false
  options.spell = false
  options.scrolloff = 0
  options.winfixbuf = true
  set_keymaps(body)
end

local function set_autocmds()
  local group = vim.api.nvim_create_augroup("present.session", { clear = true })
  local body = state.buf.body
  state.augroup = group
  vim.api.nvim_create_autocmd("VimResized", { group = group, callback = vim.schedule_wrap(function()
    if state then
      close_popup()
      vim.api.nvim_set_current_win(state.win.body)
      render()
    end
  end) })
  vim.api.nvim_create_autocmd("WinClosed", {
    group = group,
    pattern = tostring(state.win.body),
    callback = vim.schedule_wrap(M.stop),
  })
  vim.api.nvim_create_autocmd("BufEnter", { group = group, buffer = body, callback = hide_cursor })
  vim.api.nvim_create_autocmd({ "BufLeave", "CmdlineEnter" }, { group = group, callback = show_cursor })
  vim.api.nvim_create_autocmd("CmdlineLeave", {
    group = group,
    callback = vim.schedule_wrap(function()
      if state and vim.api.nvim_get_current_buf() == body then
        hide_cursor()
      end
    end),
  })
  vim.api.nvim_create_autocmd("ColorScheme", { group = group, callback = set_highlights })
end

---@class present.StartOpts
---@field path? string    Markdown file; defaults to the current buffer
---@field from_cursor? boolean Begin at the slide under the cursor

---@param opts? present.StartOpts
function M.start(opts)
  opts = opts or {}
  M.stop()

  local source, cursor = {}, nil
  if opts.path and opts.path ~= "" then
    source.path = vim.fn.fnamemodify(vim.fn.expand(opts.path), ":p")
  else
    source.buf = vim.api.nvim_get_current_buf()
    local name = vim.api.nvim_buf_get_name(source.buf)
    source.path = name ~= "" and name or nil
    cursor = vim.api.nvim_win_get_cursor(0)[1]
  end

  local lines = read_source(source)
  if not lines then
    notify("cannot read " .. (source.path or "the current buffer"), vim.log.levels.ERROR)
    return
  end
  local slides = parser.parse(lines, M.config.separator)
  if #slides == 0 then
    notify("no slides found")
    return
  end

  local index = 1
  if opts.from_cursor and cursor then
    for i, slide in ipairs(slides) do
      if slide.line <= cursor then
        index = i
      end
    end
  end

  state = {
    source = source,
    name = source.path and vim.fn.fnamemodify(source.path, ":t") or "[No Name]",
    slides = slides,
    index = index,
    origin = vim.api.nvim_get_current_win(),
    ruler = vim.o.ruler,
    buf = {},
    win = {},
  }
  set_highlights()
  vim.o.ruler = false -- the footer already says where we are
  open_windows()
  set_autocmds()
  hide_cursor()
  render()
end

--- Current position, or nil when nothing is being presented.
---@return { index: integer, total: integer, title: string }?
function M.status()
  if state then
    return { index = state.index, total = #state.slides, title = state.slides[state.index].title }
  end
end

---@param opts? present.Config
function M.setup(opts)
  opts = opts or {}
  local keymaps = vim.tbl_extend("force", M.config.keymaps, opts.keymaps or {})
  M.config = vim.tbl_deep_extend("force", M.config, opts)
  M.config.keymaps = keymaps
end

return M
