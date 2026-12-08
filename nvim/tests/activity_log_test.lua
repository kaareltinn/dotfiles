-- Headless activity log tests that run against the real config.
-- Run from the dotfiles root:
--   NVIM_ACTIVITY_LOG=$(mktemp) nvim --headless -c 'luafile nvim/tests/activity_log_test.lua'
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

local log_path = vim.env.NVIM_ACTIVITY_LOG
if not log_path then
  io.stdout:write('NVIM_ACTIVITY_LOG must point at a scratch file\n')
  vim.cmd('cq!')
end

-- Log lines without their leading timestamp.
local function log_entries()
  local entries = {}
  for _, line in ipairs(vim.fn.readfile(log_path)) do
    table.insert(entries, line:match('^%d%d%d%d%-%d%d%-%d%dT%d%d:%d%d:%d%d\t(.*)$') or ('UNPARSED ' .. line))
  end
  return entries
end

local function clear_log()
  vim.fn.writefile({}, log_path)
end

local function fresh_buffer(lines)
  vim.cmd('enew!')
  vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
  vim.api.nvim_win_set_cursor(0, { 1, 0 })
end

-- Config mapping with a string rhs keeps working and is logged once -----------

clear_log()
vim.fn.setreg('/', 'nothing')
vim.o.hlsearch = true
vim.v.hlsearch = 1
feed('<C-c>')
check('<C-c> still clears search highlighting', vim.v.hlsearch == 0)
check('<C-c> is logged once with its rhs',
  vim.deep_equal(log_entries(), { 'map\tn\t<C-c>\t:nohl<CR><C-l>' }), vim.inspect(log_entries()))
check('<C-c> keeps its rhs as the description shown by which-key',
  vim.fn.maparg('<C-c>', 'n', false, true).desc == ':nohl<CR><C-l>')

-- Visual-mode config mapping with a string rhs keeps working ------------------

clear_log()
fresh_buffer({ 'one', 'two', 'three' })
feed('VJ<Esc>')
check('visual J still moves the selected line down',
  vim.deep_equal(vim.api.nvim_buf_get_lines(0, 0, -1, false), { 'two', 'one', 'three' }),
  vim.inspect(vim.api.nvim_buf_get_lines(0, 0, -1, false)))
check('visual J is logged once', vim.deep_equal(log_entries(), { "map\tv\tJ\t:m '>+1<CR>gv=gv" }),
  vim.inspect(log_entries()))

-- Config mapping with a function rhs is logged with its description ----------

clear_log()
local called = false
vim.keymap.set({ 'n', 'x' }, '<F9>', function() called = true end, { desc = 'Activity test' })
feed('<F9>')
check('function rhs still runs', called)
check('function rhs is logged with all modes and its desc',
  vim.deep_equal(log_entries(), { 'map\tn,x\t<F9>\tActivity test' }), vim.inspect(log_entries()))

-- Mappings set outside this config are not logged ----------------------------

clear_log()
_G.activity_test_f10 = false
load([[vim.keymap.set('n', '<F10>', function() _G.activity_test_f10 = true end)]],
  '@/tmp/some-plugin/plugin/thing.lua')()
feed('<F10>')
check('foreign mapping still runs', _G.activity_test_f10)
check('foreign mapping is not logged', vim.deep_equal(log_entries(), {}), vim.inspect(log_entries()))

-- String rhs keeps counts and remapping ---------------------------------------

clear_log()
fresh_buffer({ 'one', 'two', 'three' })
vim.keymap.set('n', '<F12>', 'dd')
feed('2<F12>')
check('count applies to a string rhs',
  vim.deep_equal(vim.api.nvim_buf_get_lines(0, 0, -1, false), { 'three' }),
  vim.inspect(vim.api.nvim_buf_get_lines(0, 0, -1, false)))

fresh_buffer({ 'one', 'two' })
clear_log()
vim.keymap.set('n', '<F8>', '<F12>', { remap = true })
feed('<F8>')
check('remap = true still expands the rhs',
  vim.deep_equal(vim.api.nvim_buf_get_lines(0, 0, -1, false), { 'two' }),
  vim.inspect(vim.api.nvim_buf_get_lines(0, 0, -1, false)))
check('both the mapping and the mapping it expands to are logged',
  vim.deep_equal(log_entries(), { 'map\tn\t<F8>\t<F12>', 'map\tn\t<F12>\tdd' }), vim.inspect(log_entries()))

-- Expr function rhs still returns its keys ------------------------------------

fresh_buffer({ '' })
vim.keymap.set('n', '<F7>', function() return 'iX<Esc>' end, { expr = true })
feed('<F7>')
check('expr function rhs still inserts its keys',
  vim.deep_equal(vim.api.nvim_buf_get_lines(0, 0, -1, false), { 'X' }),
  vim.inspect(vim.api.nvim_buf_get_lines(0, 0, -1, false)))

-- Lazy-loaded plugin key: one map line plus the load and why it happened ------

clear_log()
feed('ght')
vim.wait(2000, function() return #log_entries() >= 2 end)
local entries = log_entries()
local function count(entry)
  return #vim.tbl_filter(function(e) return e == entry end, entries)
end
check('lazy keys mapping is logged once', count('map\tn\tght\t<cmd>:GitGutterLineHighlightsToggle<CR>') == 1,
  vim.inspect(entries))
check('plugin load is logged with its trigger', count('load\tvim-gitgutter\tkeys=ght') == 1, vim.inspect(entries))

-- Headless runs without NVIM_ACTIVITY_LOG do not log ---------------------------

local nvim = vim.v.progpath
local result = vim.system({ 'env', '-u', 'NVIM_ACTIVITY_LOG', nvim, '--headless',
  '-c', 'lua io.stdout:write(tostring(require("custom.activity-log").path))', '-c', 'qa!' }, { text = true }):wait()
check('headless nvim without NVIM_ACTIVITY_LOG has no log path', vim.trim(result.stdout) == 'nil',
  vim.inspect(result))

-- Report --------------------------------------------------------------------

io.stdout:write(('\n%d passed, %d failed\n'):format(passes, #failures))
for _, f in ipairs(failures) do
  io.stdout:write('FAIL ' .. f .. '\n')
end
vim.cmd(#failures == 0 and 'qa!' or 'cq!')
