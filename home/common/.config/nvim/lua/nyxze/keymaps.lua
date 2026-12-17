vim.keymap.set('n', '<Esc>', '<cmd>nohlsearch<CR>')
vim.keymap.set('i', 'jj', '<C-c>')
vim.keymap.set('v', 'J', ":m '>+1<CR>gv=gv")
vim.keymap.set('v', 'K', ":m '<-2<CR>gv=gv")

-- Centering stuff
vim.keymap.set('n', '<C-d>', '<C-d>zz')
vim.keymap.set('n', '<C-u>', '<C-u>zz')
vim.keymap.set('n', 'n', 'nzzzv')
vim.keymap.set('n', 'N', 'Nzzzv')

vim.keymap.set('n', '<leader>k', '<cmd>lnext<CR>zz')
vim.keymap.set('n', '<leader>j', '<cmd>lprev<CR>zz')

-- New tab
vim.keymap.set('n', '<C-n>', '<cmd>tabnew<CR>')

-- Disable Ctrl-z from suspending Neovim
vim.keymap.set({ 'n', 'v', 'i' }, '<C-z>', '<Nop>', { silent = true })
-- Tmux
vim.keymap.set('n', '<C-f>', '<cmd>silent !tmux neww tmux-sus<CR>')

vim.keymap.set('n', 'Q', '<nop>')
-- Copy
vim.keymap.set('x', 'p', '"_dP')

-- Comment the line or the selection. Terminals send <C-/> as <C-_>.
-- remap is required: `gc` is a mapping, not a built-in command.
for _, lhs in ipairs { '<C-/>', '<C-_>' } do
  vim.keymap.set('n', lhs, 'gcc', { remap = true, desc = '[C]omment line' })
  vim.keymap.set('i', lhs, '<C-o>gcc', { remap = true, desc = '[C]omment line' })
  vim.keymap.set('x', lhs, 'gc', { remap = true, desc = '[C]omment selection' })
end

-- Exit terminal mode in the builtin terminal with a shortcut that is a bit easier
-- for people to discover. Otherwise, you normally need to press <C-\><C-n>, which
-- is not what someone will guess without a bit more experience.
--
-- NOTE: This won't work in all terminal emulators/tmux/etc. Try your own mapping
-- or just use <C-\><C-n> to exit terminal mode
vim.keymap.set('t', '<Esc><Esc>', '<C-\\><C-n>', { desc = 'Exit terminal mode' })

-- Keybinds to make split navigation easier.
--  Use CTRL+<hjkl> to switch between windows
--  See `:help wincmd` for a list of all window commands
vim.keymap.set('n', '<C-h>', '<C-w><C-h>', { desc = 'Move focus to the left window' })
vim.keymap.set('n', '<C-l>', '<C-w><C-l>', { desc = 'Move focus to the right window' })
vim.keymap.set('n', '<C-j>', '<C-w><C-j>', { desc = 'Move focus to the lower window' })
vim.keymap.set('n', '<C-k>', '<C-w><C-k>', { desc = 'Move focus to the upper window' })

-- Save with C-s
vim.keymap.set({ 'n', 'i', 's', 'x' }, '<C-s>', '<cmd>w<CR>', { desc = '[S]ave a file', silent = true })
vim.keymap.set('n', '<leader>p', ':', { desc = 'Open command line' })

-- Set executable
vim.keymap.set('n', '<leader>X', '<cmd>!chmod +x %<CR>', { desc = 'Set e[X]ecutable', silent = true })

vim.keymap.set('n', '<leader>gb', function()
  require('gitsigns').blame_line { full = true }
end, { desc = '[G]it [B]lame ' })

vim.keymap.set('n', '<leader><Tab>', '<C-^>', { desc = 'Toggle last buffer' })
vim.keymap.set('n', '<C-Tab>', '<C-^>', { desc = 'Toggle last buffer' })

vim.keymap.set('n', '<leader>q', '<cmd>bdelete<CR>', { desc = '[Q]uit buffer' })

