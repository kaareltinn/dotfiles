-- Headless checks that nvim tells Rex it runs in a pane, so Rex's Ctrl-hjkl bindings
-- forward the keys to nvim (see rex/init.lua).
-- Run from the dotfiles root:
--   nvim --headless -c 'luafile nvim/tests/rex_navigation_test.lua'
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

local idle_report = '\27]7501;id=nvim:state=idle:app=nvim\27\\'
local clear_report = '\27]7501;id=nvim:state=clear\27\\'

-- Starts a headless nvim with the real config, quits it once startup (VimEnter) is done,
-- and returns what it wrote to stderr. A plain `-c qa!` would quit before VimEnter.
local function nvim_stderr(env_args)
  local cmd = { 'env', '-u', 'TMUX', '-u', 'TMUX_PANE', '-u', 'HERDR_PANE_ID', '-u', 'REX_BLOCK' }
  vim.list_extend(cmd, env_args)
  vim.list_extend(cmd, { vim.v.progpath, '--headless', '-c', 'lua vim.schedule(function() vim.cmd("qa!") end)' })
  return vim.system(cmd, { text = true }):wait().stderr
end

-- In a Rex pane nvim reports itself on start and clears the report on exit --------

local in_rex = nvim_stderr({ 'REX_BLOCK=block:test' })
local idle_at = in_rex:find(idle_report, 1, true)
local clear_at = in_rex:find(clear_report, 1, true)
check('nvim in a Rex pane reports app=nvim on start', idle_at ~= nil, vim.inspect(in_rex))
check('nvim in a Rex pane clears its report on exit', clear_at ~= nil and idle_at ~= nil and clear_at > idle_at,
  vim.inspect(in_rex))

-- Outside Rex nothing is reported ----------------------------------------------

local outside_rex = nvim_stderr({})
check('nvim outside Rex sends no program status', not outside_rex:find('\27]7501;', 1, true), vim.inspect(outside_rex))

-- In tmux inside Rex, tmux owns navigation, so nvim does not report to Rex ------

local tmux_in_rex = nvim_stderr({ 'REX_BLOCK=block:test', 'TMUX=/tmp/tmux-test,1,0' })
check('nvim in tmux inside Rex sends no program status', not tmux_in_rex:find('\27]7501;', 1, true),
  vim.inspect(tmux_in_rex))

-- Report --------------------------------------------------------------------

io.stdout:write(('\n%d passed, %d failed\n'):format(passes, #failures))
for _, f in ipairs(failures) do
  io.stdout:write('FAIL ' .. f .. '\n')
end
vim.cmd(#failures == 0 and 'qa!' or 'cq!')
