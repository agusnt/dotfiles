-- Config snips (loaded lazily: each language module on its first FileType)
-- @Author: Navarro Torres, Agustín
-- @Email: agusnavarro11@gmail.com

-- filetype -> snippet module (extensions such as cpp -> c live inside the modules)
local modules = {
  sh = 'sh', bash = 'sh',
  c = 'c', cpp = 'cpp',
  python = 'python', lua = 'lua', rust = 'rust',
  tex = 'tex', plaintex = 'tex',
  html = 'html',
  markdown = 'markdown',
}

local loaded = {}
local function load(name)
  if loaded[name] then return end
  loaded[name] = true
  require('snip/' .. name)
end

local function on_filetype(ft)
  if not loaded.vscode then
    loaded.vscode = true
    require("luasnip.loaders.from_vscode").lazy_load() -- friendly-snippets
    load('all')
  end
  local mod = modules[ft]
  if mod then load(mod) end
end

vim.api.nvim_create_autocmd('FileType', {
  group = vim.api.nvim_create_augroup('UserSnippets', { clear = true }),
  callback = function(ev) on_filetype(ev.match) end,
})

-- This module is loaded after the first draw, when FileType has already fired
-- for the buffers opened from the command line: cover them now
for _, buf in ipairs(vim.api.nvim_list_bufs()) do
  if vim.api.nvim_buf_is_loaded(buf) and vim.bo[buf].filetype ~= '' then
    on_filetype(vim.bo[buf].filetype)
  end
end
