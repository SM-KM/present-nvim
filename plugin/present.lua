if vim.g.loaded_present then
  return
end
vim.g.loaded_present = true

local command = vim.api.nvim_create_user_command

local function present()
  return require("present")
end

command("PresentStart", function(args)
  present().start({ path = args.args, from_cursor = args.bang })
end, { nargs = "?", complete = "file", bang = true, desc = "Present markdown (! starts at the cursor)" })

command("PresentStop", function()
  present().stop()
end, { desc = "Close the presentation" })

command("PresentNext", function(args)
  present().next(args.count)
end, { count = 1, desc = "Next slide" })

command("PresentPrev", function(args)
  present().prev(args.count)
end, { count = 1, desc = "Previous slide" })

command("PresentFirst", function()
  present().first()
end, { desc = "First slide" })

command("PresentLast", function()
  present().last()
end, { desc = "Last slide" })

command("PresentGoto", function(args)
  local index = tonumber(args.args)
  if not index then
    vim.notify("present: not a slide number: " .. args.args, vim.log.levels.ERROR)
    return
  end
  present().goto_slide(math.floor(index))
end, { nargs = 1, desc = "Go to slide number" })

command("PresentToc", function()
  present().toc()
end, { desc = "Table of contents" })

command("PresentReload", function()
  present().reload()
end, { desc = "Re-read the slides" })

command("PresentHelp", function()
  present().help()
end, { desc = "Show presentation keys" })
