-- Turns markdown lines into slides. Pure Lua: no windows, no buffers.
local M = {}

---@class present.Slide
---@field title string  Heading text, or "" when the slide has none
---@field body string[] Lines shown under the title
---@field line integer  Source line where the slide starts (1-based)

--- Returns a function that is fed lines in order and reports whether each one
--- belongs to a fenced code block (the fences included).
local function fence_tracker()
  local open
  return function(line)
    local marker, rest = line:match("^%s*([`~]+)(.*)$")
    if marker and #marker >= 3 and marker == marker:sub(1, 1):rep(#marker) then
      if not open then
        open = marker
        return true
      elseif marker:sub(1, 1) == open:sub(1, 1) and #marker >= #open and rest:match("^%s*$") then
        open = nil
        return true
      end
    end
    return open ~= nil
  end
end

--- A `---` rule. It must follow a blank line, otherwise markdown reads it as a
--- heading underline.
local function is_rule(lines, i, first)
  return lines[i]:match("^%-%-%-+%s*$") ~= nil and (i == first or lines[i - 1]:match("^%s*$") ~= nil)
end

--- Index of the first line after the YAML front matter, if there is any.
local function content_start(lines)
  if lines[1] ~= "---" or not (lines[2] or ""):match("^[%w_-]+:") then
    return 1
  end
  for i = 3, #lines do
    if lines[i] == "---" or lines[i] == "..." then
      return i + 1
    end
  end
  return 1
end

local function has_rule(lines, first)
  local in_fence = fence_tracker()
  for i = first, #lines do
    if not in_fence(lines[i]) and is_rule(lines, i, first) then
      return true
    end
  end
  return false
end

local function heading_text(line)
  local text = line:match("^#+%s+(.*)$")
  return text and (text:gsub("%s+#+%s*$", ""):gsub("%s+$", ""))
end

local function make_slide(chunk)
  local body, title, line = {}, "", nil
  local in_fence = fence_tracker()
  for _, item in ipairs(chunk) do
    local text = item.text
    local fenced = in_fence(text)
    local blank = text:match("^%s*$") ~= nil
    if not blank then
      line = line or item.line
    end
    -- Only a heading that opens the slide becomes its title.
    local heading = not fenced and title == "" and #body == 0 and heading_text(text)
    if heading then
      title = heading
    elseif not (blank and #body == 0) then
      body[#body + 1] = text
    end
  end
  while #body > 0 and body[#body]:match("^%s*$") do
    body[#body] = nil
  end
  if line then
    return { title = title, body = body, line = line }
  end
end

--- Split markdown into slides.
---@param lines string[]
---@param separator? "auto"|"rule"|"heading" `rule` splits on `---`, `heading`
---  on `#` and `##`. `auto` picks `rule` when the document contains one.
---@return present.Slide[]
function M.parse(lines, separator)
  local first = content_start(lines)
  separator = separator or "auto"
  if separator == "auto" then
    separator = has_rule(lines, first) and "rule" or "heading"
  end

  local slides, chunk = {}, {}
  local function flush()
    slides[#slides + 1] = make_slide(chunk)
    chunk = {}
  end

  local in_fence = fence_tracker()
  for i = first, #lines do
    local text = lines[i]
    local fenced = in_fence(text)
    if not fenced and separator == "rule" and is_rule(lines, i, first) then
      flush()
    else
      if not fenced and separator == "heading" and text:match("^##?%s") then
        flush()
      end
      chunk[#chunk + 1] = { text = text, line = i }
    end
  end
  flush()
  return slides
end

--- Heading text without inline markdown, for places that show plain text.
---@param text string
---@return string
function M.plain(text)
  return (text:gsub("!?%[([^%]]*)%]%b()", "%1"):gsub("`", ""):gsub("%*%*", ""):gsub("__", ""):gsub("~~", ""):gsub("%*([^%*]+)%*", "%1"))
end

return M
