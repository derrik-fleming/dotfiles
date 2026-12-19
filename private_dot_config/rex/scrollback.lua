---@diagnostic disable: undefined-global
-- Standalone viewer: do not load the user's plugins or trust captured modelines.
vim.opt.loadplugins = false
vim.opt.modeline = false
vim.opt.swapfile = false
vim.opt.undofile = false
vim.opt.backup = false
vim.opt.writebackup = false
vim.opt.clipboard = "unnamedplus"
vim.opt.number = true
vim.opt.ignorecase = true
vim.opt.smartcase = true
vim.opt.incsearch = true
vim.opt.hlsearch = true
vim.opt.statusline = " Scrollback | / search | n/N next/prev | v/V select | y copy | q close %=%l/%L "
vim.keymap.set({ "n", "x" }, "y", '"+y')
vim.keymap.set("n", "Y", '"+y$')
vim.keymap.set("n", "q", "<cmd>qa!<CR>", { silent = true })
