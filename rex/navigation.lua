-- Loaded by every host's init.lua with require('navigation'), because each Rex server reads
-- only its own config file and a host without these bindings sends Ctrl-hjkl to the shell.

local terminal = 'com.superlogical.terminal'

-- Seamless Ctrl-hjkl navigation between Rex panes and nvim splits, like vim-tmux-navigator.
-- nvim reports itself with a Program Status record whose app is nvim (see
-- nvim/lua/plugins/tmux.lua). The process name can't be used, because atuin's pty-proxy
-- hides nvim from Rex. In an nvim pane the key goes on to nvim, which moves between its
-- splits and asks Rex to move focus when it is already at the edge.
local navigation_keys = { left = 'ctrl+h', down = 'ctrl+j', up = 'ctrl+k', right = 'ctrl+l' }

local function runs_nvim(block_id)
  local status = rex.block.call(terminal, 'program_status', { block_id = block_id })
  for _, record in ipairs((status and status.records) or {}) do
    if record.app == 'nvim' then
      return true
    end
  end
  return false
end

local function navigate(direction)
  return function(ctx)
    if ctx.block_id ~= nil and runs_nvim(ctx.block_id) then
      -- Not handled here, so Rex sends the key to nvim.
      return false
    end
    local _, err = rex.session.focus_direction{ direction = direction }
    if err ~= nil then error(err, 0) end
    return true
  end
end

for direction, key in pairs(navigation_keys) do
  rex.bind(key, navigate(direction))
end
