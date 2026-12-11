-- Set the color schema: gruvbox-material (dark, medium background, "material"
-- foreground), the same palette as the rest of the desktop (colors/palette.sh)
-- @Author: Navarro Torres, Agustín
-- @Email: agusnavarro11@gmail.com

vim.o.background = 'dark'
vim.g.gruvbox_material_background = 'medium'
vim.g.gruvbox_material_foreground = 'material'
vim.g.gruvbox_material_better_performance = 1
vim.g.gruvbox_material_enable_italic = 1

-- Dimmed listchars (a colorscheme clears highlights, so reapply after each one)
vim.api.nvim_create_autocmd('ColorScheme', {
  pattern = 'gruvbox-material',
  callback = function()
    vim.api.nvim_set_hl(0, 'SpecialKey', { fg = '#5a524c' })
  end,
})

if not pcall(vim.cmd.colorscheme, 'gruvbox-material') then
  vim.cmd.colorscheme('default')
end
