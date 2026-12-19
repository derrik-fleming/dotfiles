-- Options are automatically loaded before lazy.nvim startup
-- Default options that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/options.lua
-- Add any additional options here
vim.g.autoformat = true
vim.g.editorconfig = true
vim.g.lazyvim_picker = "fzf"

-- Listen to macOS directly so even an unfocused terminal follows appearance changes.
if vim.fn.has("macunix") == 1 then
  local watcher = vim.fn.stdpath("config") .. "/scripts/appearance.js"
  vim.fn.jobstart({ "/usr/bin/osascript", "-l", "JavaScript", watcher }, {
    on_stdout = function(_, lines)
      for _, mode in ipairs(lines) do
        if mode == "light" or mode == "dark" then
          vim.o.background = mode
        end
      end
    end,
  })
end
