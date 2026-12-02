-- From-scratch config. No plugin manager and no network access.
vim.g.mapleader = " "

vim.opt.number = true
vim.opt.relativenumber = true
vim.opt.expandtab = true
vim.opt.shiftwidth = 4
vim.opt.tabstop = 4
vim.opt.termguicolors = true
vim.opt.swapfile = false
vim.opt.undofile = true
vim.opt.ignorecase = true
vim.opt.smartcase = true
-- Loads personal config from /work/.nvim/ so it can override the core settings above.
require("personal").load()
-- Checks required executables and plugins, and prints a notice for anything missing.
require("requirements").startup()
require("navigation").setup()
require("lsp").setup()
