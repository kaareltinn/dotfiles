-- Headless theme tests that run against the real config.
-- Run from the dotfiles root:
--   nvim --headless -c 'luafile nvim/tests/theme_test.lua'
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

local function hl_link(name)
  return vim.api.nvim_get_hl(0, { name = name }).link
end

local ok, auto_dark_mode = pcall(require, 'auto-dark-mode')
check('auto-dark-mode is loaded at startup', ok and auto_dark_mode.options ~= nil)

if ok and auto_dark_mode.options then
  -- Light mode ----------------------------------------------------------------

  auto_dark_mode.options.set_light_mode()
  check('light mode uses dayfox', vim.g.colors_name == 'dayfox', vim.g.colors_name)
  check('light mode sets a light background', vim.o.background == 'light', vim.o.background)
  check('light mode keeps the elixir module highlight', hl_link('@module.elixir') == 'Type',
    hl_link('@module.elixir'))
  check('light mode keeps the ruby symbol highlight', hl_link('@string.special.symbol.ruby') == 'Identifier',
    hl_link('@string.special.symbol.ruby'))

  -- Dark mode -----------------------------------------------------------------

  auto_dark_mode.options.set_dark_mode()
  check('dark mode uses nord', vim.g.colors_name == 'nord', vim.g.colors_name)
  check('dark mode sets a dark background', vim.o.background == 'dark', vim.o.background)
  check('dark mode keeps the elixir module highlight', hl_link('@module.elixir') == 'Type',
    hl_link('@module.elixir'))
  check('dark mode keeps the ruby symbol highlight', hl_link('@string.special.symbol.ruby') == 'Identifier',
    hl_link('@string.special.symbol.ruby'))

  -- The terminal background wins over the system appearance -----------------

  local function terminal_reports(sequence)
    vim.api.nvim_exec_autocmds('TermResponse', { data = { sequence = sequence } })
  end

  -- Ghostty's nord background, #2e3440
  terminal_reports('\027]11;rgb:2e2e/3434/4040')
  check('a dark terminal uses nord', vim.g.colors_name == 'nord', vim.g.colors_name)

  auto_dark_mode.options.set_light_mode()
  check('a dark terminal keeps nord when the system turns light', vim.g.colors_name == 'nord', vim.g.colors_name)
  check('a dark terminal keeps a dark background when the system turns light', vim.o.background == 'dark',
    vim.o.background)

  terminal_reports('\027]11;rgba:ffff/ffff/ffff/ffff')
  check('a light terminal uses dayfox', vim.g.colors_name == 'dayfox', vim.g.colors_name)
  check('a light terminal sets a light background', vim.o.background == 'light', vim.o.background)

  auto_dark_mode.options.set_dark_mode()
  check('a light terminal keeps dayfox when the system turns dark', vim.g.colors_name == 'dayfox', vim.g.colors_name)

  terminal_reports('\027]10;rgb:0000/0000/0000')
  check('other terminal responses are ignored', vim.g.colors_name == 'dayfox', vim.g.colors_name)
end

-- lualine follows the colorscheme -------------------------------------------

check('lualine theme follows the colorscheme', require('lualine').get_config().options.theme == 'auto',
  vim.inspect(require('lualine').get_config().options.theme))

-- Report --------------------------------------------------------------------

io.stdout:write(('\n%d passed, %d failed\n'):format(passes, #failures))
for _, f in ipairs(failures) do
  io.stdout:write('FAIL ' .. f .. '\n')
end
vim.cmd(#failures == 0 and 'qa!' or 'cq!')
