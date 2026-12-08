-- Uses the terminal's background (nord when dark, dayfox when light) and
-- follows the macOS appearance only when the terminal does not report one
return {
  {
    'f-person/auto-dark-mode.nvim',
    lazy = false,
    opts = {
      set_dark_mode = function()
        require('custom.theme').system_appearance('dark')
      end,
      set_light_mode = function()
        require('custom.theme').system_appearance('light')
      end,
      fallback = 'dark',
    },
    config = function(_, opts)
      require('custom.theme').setup()
      require('auto-dark-mode').setup(opts)
    end,
  },
}
