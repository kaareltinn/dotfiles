-- Appends plugin loads and uses of this config's mappings to one log file, so
-- plugins and mappings that never show up in it can be found and removed.
--
-- Line formats (tab separated):
--   <timestamp>  load  <plugin>  <why lazy.nvim loaded it, e.g. keys=ght>
--   <timestamp>  map   <modes>   <lhs>  <desc, or the rhs when there is no desc>
--
-- The log lives in stdpath('state')/activity.log. NVIM_ACTIVITY_LOG overrides
-- the path; headless runs only log when it is set, so scripts and tests stay
-- out of the real log.
local M = {}

local lazy_keys_source = 'lazy/core/handler/keys.lua'

local function write(...)
  local file = io.open(M.path, 'a')
  if not file then
    vim.notify_once('activity-log: cannot open ' .. M.path, vim.log.levels.WARN)
    return
  end
  file:write(table.concat({ os.date('%Y-%m-%dT%H:%M:%S'), ... }, '\t') .. '\n')
  file:close()
end

-- ~/.config/nvim is a symlink farm into the dotfiles repo, so a mapping can be
-- defined from a file under either path.
local function config_dirs()
  local config = vim.fn.stdpath('config')
  return {
    config .. '/',
    vim.fn.fnamemodify(vim.fn.resolve(config .. '/init.lua'), ':h') .. '/',
  }
end

-- A mapping counts as ours when it is set from this config, or by lazy.nvim
-- from a `keys` spec. For `keys`, lazy.nvim first sets a stub that loads the
-- plugin and replays the keys into the real mapping set from `_set`; only the
-- real one is logged so each keypress counts once.
local function is_config_mapping(caller, dirs)
  if caller.source:sub(1, 1) ~= '@' then
    return false
  end
  local source = vim.fn.fnamemodify(caller.source:sub(2), ':p')
  if vim.endswith(source, lazy_keys_source) then
    return caller.name == '_set'
  end
  for _, dir in ipairs(dirs) do
    if vim.startswith(source, dir) then
      return true
    end
  end
  return false
end

local function with_logging(mode, lhs, rhs, opts)
  local modes = type(mode) == 'table' and table.concat(mode, ',') or mode
  local label = opts.desc or (type(rhs) == 'string' and rhs) or ''

  if type(rhs) == 'function' then
    return function(...)
      write('map', modes, lhs, label)
      return rhs(...)
    end, opts
  end

  -- A string rhs becomes an expr mapping that returns the same keys, which
  -- then run with the mapping's original remap setting. The rhs stays visible
  -- as the desc, which is what which-key shows for mappings without one.
  return function()
    write('map', modes, lhs, label)
    return rhs
  end, vim.tbl_extend('force', opts, { expr = true, replace_keycodes = true, desc = label })
end

local function wrap_keymap_set()
  local keymap_set = vim.keymap.set
  local dirs = config_dirs()

  vim.keymap.set = function(mode, lhs, rhs, opts)
    opts = opts or {}
    local caller = debug.getinfo(2, 'Sn')
    -- String rhs that is already an expr, or that does nothing, is left as is.
    local loggable = type(rhs) == 'function'
      or (type(rhs) == 'string' and rhs ~= '' and rhs:lower() ~= '<nop>' and not opts.expr)
    if loggable and is_config_mapping(caller, dirs) then
      rhs, opts = with_logging(mode, lhs, rhs, opts)
    end
    return keymap_set(mode, lhs, rhs, opts)
  end
end

local function load_reason(plugin_name)
  local loaded = require('lazy.core.config').plugins[plugin_name]._.loaded
  local reasons = {}
  for key, value in pairs(loaded) do
    if key ~= 'time' and key ~= 'source' then
      table.insert(reasons, key .. '=' .. tostring(value))
    end
  end
  table.sort(reasons)
  return table.concat(reasons, ' ')
end

local function log_plugin_loads()
  vim.api.nvim_create_autocmd('User', {
    pattern = 'LazyLoad',
    callback = function(event)
      write('load', event.data, load_reason(event.data))
    end,
  })
end

-- Must run before any mapping is defined and before lazy.nvim is set up.
M.setup = function()
  M.path = vim.env.NVIM_ACTIVITY_LOG
  if not M.path then
    if vim.tbl_contains(vim.v.argv, '--headless') then
      return
    end
    M.path = vim.fn.stdpath('state') .. '/activity.log'
  end
  wrap_keymap_set()
  log_plugin_loads()
end

return M
