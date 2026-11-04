-- Inside herdr, move between splits and hand off to the neighbouring herdr pane at the edge.
-- The herdr side lives in ~/bin/herdr-navigate.
local function herdr_navigate(wincmd, direction)
  local win = vim.api.nvim_get_current_win()
  vim.cmd('wincmd ' .. wincmd)
  if vim.api.nvim_get_current_win() == win then
    vim.system({ vim.env.HERDR_BIN_PATH or 'herdr', 'pane', 'focus', '--direction', direction, '--pane', vim.env.HERDR_PANE_ID })
  end
end

local function navigate(wincmd, direction, tmux_command)
  return function()
    if vim.env.TMUX == nil and vim.env.HERDR_PANE_ID ~= nil then
      herdr_navigate(wincmd, direction)
    else
      vim.cmd(tmux_command)
    end
  end
end

-- Tell tmux this pane runs nvim, so its Ctrl-hjkl bindings forward the keys here (see tmux.conf).
local function set_tmux_is_vim(enabled)
  if vim.env.TMUX_PANE == nil then
    return
  end
  if enabled then
    vim.system({ 'tmux', 'set-option', '-p', '-t', vim.env.TMUX_PANE, '@is_vim', '1' })
  else
    vim.system({ 'tmux', 'set-option', '-pu', '-t', vim.env.TMUX_PANE, '@is_vim' }):wait()
  end
end

vim.api.nvim_create_autocmd({ 'VimEnter', 'VimResume' }, { callback = function() set_tmux_is_vim(true) end })
vim.api.nvim_create_autocmd({ 'VimLeavePre', 'VimSuspend' }, { callback = function() set_tmux_is_vim(false) end })

return {
  {
    'alexghergh/nvim-tmux-navigation',
    opts = {
      disable_when_zoomed = true
    },
    keys = {
      {'<C-h>', navigate('h', 'left', 'NvimTmuxNavigateLeft')},
      {'<C-j>', navigate('j', 'down', 'NvimTmuxNavigateDown')},
      {'<C-k>', navigate('k', 'up', 'NvimTmuxNavigateUp')},
      {'<C-l>', navigate('l', 'right', 'NvimTmuxNavigateRight')},
    }
  },
}
