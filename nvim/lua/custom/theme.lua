-- Picks the colorscheme from the terminal's background color, and falls back
-- to the system appearance when the terminal has not reported one.
local M = {}

local colorschemes = { dark = 'nord', light = 'dayfox' }

-- Background ('dark' or 'light') the terminal reported, nil until it answers
local terminal_background = nil

local function apply(background)
  vim.o.background = background
  vim.cmd.colorscheme(colorschemes[background])
end

-- Hex color component of 1 to 4 digits, scaled to 0.0..1.0
local function intensity(hex)
  return tonumber(hex, 16) / tonumber(string.rep('f', #hex), 16)
end

-- Reads 'dark' or 'light' from an OSC 11 response such as
-- ESC ] 11 ; rgb:2e2e/3434/4040, nil for any other sequence
local function background_from_osc11(sequence)
  local r, g, b = sequence:match('^\027%]11;rgba?:(%x%x?%x?%x?)/(%x%x?%x?%x?)/(%x%x?%x?%x?)')
  if not r then
    return nil
  end
  local luminance = 0.299 * intensity(r) + 0.587 * intensity(g) + 0.114 * intensity(b)
  return luminance < 0.5 and 'dark' or 'light'
end

-- Called with 'dark' or 'light' whenever the system appearance changes
function M.system_appearance(background)
  if terminal_background == nil then
    apply(background)
  end
end

function M.setup()
  -- Neovim asks the terminal for its background color (OSC 11) at startup
  vim.api.nvim_create_autocmd('TermResponse', {
    nested = true,
    callback = function(args)
      local background = background_from_osc11(args.data.sequence)
      if background then
        terminal_background = background
        apply(background)
      end
    end,
  })
end

return M
