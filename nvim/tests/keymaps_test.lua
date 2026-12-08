-- Headless keymap tests that run against the real config.
-- Run from the dotfiles root:
--   nvim --headless -c 'luafile nvim/tests/keymaps_test.lua'
-- Exits 0 when every check passes, 1 otherwise.

local failures = {}
local passes = 0

local function check(name, ok, detail)
  if ok then
    passes = passes + 1
  else
    table.insert(failures, name .. (detail and (': ' .. detail) or ''))
  end
end

local function feed(keys)
  vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(keys, true, false, true), 'mx', false)
end

local function leader_lhs_list(maps)
  local list = {}
  for _, m in ipairs(maps) do
    if m.lhs:sub(1, 1) == vim.g.mapleader then
      table.insert(list, m.lhs)
    end
  end
  return list
end

local function has_lhs(maps, lhs)
  for _, m in ipairs(maps) do
    if m.lhs == lhs then
      return true
    end
  end
  return false
end

local function listed_buffers()
  return vim.tbl_filter(function(b) return vim.bo[b].buflisted end, vim.api.nvim_list_bufs())
end

local function edit_tmp_files(count)
  local dir = vim.fn.tempname()
  vim.fn.mkdir(dir, 'p')
  local bufs = {}
  for i = 1, count do
    local path = dir .. '/file' .. i .. '.txt'
    vim.fn.writefile({ 'line 1', 'line 2', 'line 3', 'line 4', 'line 5' }, path)
    vim.cmd('edit ' .. vim.fn.fnameescape(path))
    table.insert(bufs, vim.api.nvim_get_current_buf())
  end
  return bufs
end

local function reset_buffers()
  vim.cmd('silent! only')
  vim.cmd('silent! %bwipeout!')
end

local function lazy_plugin_loaded(name)
  local plugin = require('lazy.core.config').plugins[name]
  return plugin ~= nil and plugin._.loaded ~= nil
end

local notifications = {}
vim.notify = function(msg)
  table.insert(notifications, msg)
end

-- lazy.nvim fires VeryLazy on UIEnter, which never happens headless.
if not vim.g.did_very_lazy then
  vim.api.nvim_exec_autocmds('User', { pattern = 'VeryLazy', modeline = false })
end
-- Load plugins whose mappings are only defined once they load.
require('lazy').load({ plugins = { 'conform.nvim' } })
require('nvim-tree.api').tree.open()
require('nvim-tree.api').tree.close()

-- which-key -----------------------------------------------------------------

check('which-key is loaded', lazy_plugin_loaded('which-key.nvim'))

-- Global leader mappings ----------------------------------------------------

local global_maps = vim.api.nvim_get_keymap('n')
local leader_maps = leader_lhs_list(global_maps)

for _, a in ipairs(leader_maps) do
  for _, b in ipairs(leader_maps) do
    if a ~= b and vim.startswith(b, a) then
      check('no global leader mapping is a prefix of another', false, a .. ' is a prefix of ' .. b)
    end
  end
end

for _, lhs in ipairs({ ',tt', ',tn', ',tl', ',ta', ',cf', ',bd', ',bo', ',uw', 'H', 'L' }) do
  check('mapping exists: ' .. lhs, has_lhs(global_maps, lhs))
end

for _, lhs in ipairs({ ',t', ',s', ',l', ',a', ',d', ',z', ',x', ',mp' }) do
  check('mapping removed: ' .. lhs, not has_lhs(global_maps, lhs))
end

-- LSP buffer mappings -------------------------------------------------------

reset_buffers()
edit_tmp_files(1)
local lsp_buf = vim.api.nvim_get_current_buf()
vim.api.nvim_exec_autocmds('LspAttach', { buffer = lsp_buf, data = { client_id = 0 } })
local buf_maps = vim.api.nvim_buf_get_keymap(lsp_buf, 'n')

for _, lhs in ipairs({ '<C-N>', '<C-P>' }) do
  check('LSP buffer mapping exists: ' .. lhs, has_lhs(buf_maps, lhs))
end
for _, lhs in ipairs({ ',dn', ',dp' }) do
  check('LSP buffer mapping removed: ' .. lhs, not has_lhs(buf_maps, lhs))
end

for _, a in ipairs(leader_maps) do
  for _, b in ipairs(leader_lhs_list(buf_maps)) do
    if a ~= b and (vim.startswith(b, a) or vim.startswith(a, b)) then
      check('no LSP buffer leader mapping overlaps a global one', false, a .. ' overlaps ' .. b)
    end
  end
end

local ns = vim.api.nvim_create_namespace('keymaps_test')
vim.diagnostic.set(ns, lsp_buf, {
  { lnum = 1, col = 0, message = 'first', severity = vim.diagnostic.severity.ERROR },
  { lnum = 3, col = 0, message = 'second', severity = vim.diagnostic.severity.ERROR },
})
vim.api.nvim_win_set_cursor(0, { 1, 0 })
feed('<C-n>')
check('<C-n> jumps to next diagnostic', vim.api.nvim_win_get_cursor(0)[1] == 2)
-- vim.diagnostic.jump() opens its float on vim.schedule.
check('<C-n> opens the diagnostic float', vim.wait(500, function()
  return vim.iter(vim.api.nvim_list_wins()):any(function(w)
    return vim.api.nvim_win_get_config(w).relative ~= ''
  end)
end))
feed('<C-n>')
check('<C-n> jumps to the following diagnostic', vim.api.nvim_win_get_cursor(0)[1] == 4)
feed('<C-p>')
check('<C-p> jumps to previous diagnostic', vim.api.nvim_win_get_cursor(0)[1] == 2)
vim.cmd('silent! close')

-- Buffer navigation ---------------------------------------------------------

reset_buffers()
local bufs = edit_tmp_files(3)
vim.api.nvim_set_current_buf(bufs[2])
feed('L')
check('L goes to next buffer', vim.api.nvim_get_current_buf() == bufs[3])
feed('H')
check('H goes to previous buffer', vim.api.nvim_get_current_buf() == bufs[2])

-- <leader>bd keeps the window layout ----------------------------------------

reset_buffers()
bufs = edit_tmp_files(2)
vim.cmd('vsplit')
vim.api.nvim_set_current_buf(bufs[1])
local windows_before = #vim.api.nvim_list_wins()
feed(',bd')
check('<leader>bd keeps the window open', #vim.api.nvim_list_wins() == windows_before)
check('<leader>bd removes the buffer from the list', not vim.bo[bufs[1]].buflisted)

-- <leader>bo closes all other buffers ---------------------------------------

reset_buffers()
bufs = edit_tmp_files(3)
vim.api.nvim_set_current_buf(bufs[2])
feed(',bo')
local listed = listed_buffers()
check('<leader>bo leaves only the current buffer', #listed == 1 and listed[1] == bufs[2],
  vim.inspect(listed))

-- <leader>uw toggles soft wrap ----------------------------------------------

reset_buffers()
edit_tmp_files(1)
vim.wo.wrap = true
notifications = {}
feed(',uw')
check('<leader>uw turns wrap off', vim.wo.wrap == false)
feed(',uw')
check('<leader>uw turns wrap on', vim.wo.wrap == true)
check('<leader>uw notifies the wrap state',
  vim.deep_equal(notifications, { 'Wrap: off', 'Wrap:  on' }), vim.inspect(notifications))

-- Report --------------------------------------------------------------------

io.stdout:write(('\n%d passed, %d failed\n'):format(passes, #failures))
for _, f in ipairs(failures) do
  io.stdout:write('FAIL ' .. f .. '\n')
end
vim.cmd(#failures == 0 and 'qa!' or 'cq!')
