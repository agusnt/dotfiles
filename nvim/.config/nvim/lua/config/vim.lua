-- Syntax, number, limit, encoding, tab, fold, backspace, spell
-- @Author: Navarro Torres, Agustín
-- @Email: agusnavarro11@gmail.com

vim.g.mapleader      = ","    -- Change mapleader
vim.g.maplocalleader = "\\"

-- Tab configuration, space instead of tab, 2-size
vim.opt.expandtab    = true -- True for using spaces instead of tab
vim.opt.tabstop      = 2
vim.opt.shiftwidth   = 2
vim.o.backspace      = "indent,eol,start"

-- Search, editing and window behaviour
vim.o.ignorecase = true
vim.o.smartcase  = true
vim.o.inccommand = "split"  -- Live preview of :s
vim.o.undofile   = true     -- Persistent undo
vim.o.scrolloff  = 8
vim.o.splitright = true
vim.o.splitbelow = true
vim.o.updatetime = 250
vim.o.cursorline = true
vim.o.confirm    = true     -- Ask instead of failing on unsaved changes
vim.o.timeoutlen = 300      -- Faster which-key and mapping sequences
vim.o.winborder  = "rounded" -- Border on every floating window

-- Messages and cmdline: built-in ui2 (Neovim 0.13, experimental; replaces noice.nvim).
-- Messages go to a small window that disappears on its own; :messages opens the pager.
require('vim._core.ui2').enable({ msg = { targets = 'msg' } })
vim.o.shortmess = vim.o.shortmess .. 'WS' -- No "written" message; search count is in lualine

-- Encode and spell
vim.o.spelllang = "en"
vim.o.spell     = false

-- Number relatives
vim.o.nu        = true
vim.o.rnu       = true
--vim.wo.statuscolumn  = '%=%s %=%r '

-- Merge signcolumn and number column into one
vim.o.signcolumn = "yes:1"

-- This variable must be enabled for colors to be applied properly
vim.o.termguicolors = true

-- Conceal only where it is wanted (it hides quotes in JSON/Markdown otherwise).
-- vim.wo[0][0] is :setlocal; plain vim.wo.x also sets the global value, which
-- the next buffer shown in the window would inherit.
vim.api.nvim_create_autocmd('FileType', {
  pattern = { 'norg', 'tex', 'plaintex', 'markdown' },
  callback = function() vim.wo[0][0].conceallevel = 2 end,
})

-- rustaceanvim reads this once, when the first Rust buffer is set up. That can
-- be before config/lsp.lua loads (`nvim src/main.rs`), so it lives here.
vim.g.rustaceanvim = {
  server = {
    default_settings = {
      ['rust-analyzer'] = { check = { command = 'clippy' } },
    },
  },
}

-- Fold
vim.opt.foldmethod = 'expr'
vim.opt.foldexpr = 'v:lua.vim.treesitter.foldexpr()'
vim.opt.foldlevelstart = 99 -- Everthing unfolding
vim.opt.foldlevel = 99      -- nvim-ufo needs open folds to start with

-- Smart indent
vim.opt.smartindent = false

-- Indent while wrapping
vim.opt.wrap = true
vim.opt.breakindent = true
vim.opt.showbreak = "↳ "

-- System clipboard
vim.opt.clipboard = "unnamedplus"

-- Disable providers
vim.g.loaded_node_provider = 0
vim.g.loaded_perl_provider = 0
vim.g.loaded_python3_provider = 0

-- Special characters
vim.opt.list = true
vim.opt.listchars = {
  tab = '→ ',
  trail = '·', -- Trailing spaces
  nbsp = '␣',  -- Non-breaking spaces
}
-- SpecialKey is set in config/colorschema.lua (a colorscheme would clear it here)

-- DNS server
vim.env.HOSTALIASES = "/dev/null"
vim.env.NODE_OPTIONS = "--dns-result-order=ipv4first"

vim.g.tex_flavor = "latex"
