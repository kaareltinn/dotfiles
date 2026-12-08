-- Only the bufdelete utility is used: deletes buffers without closing their windows.
return {
  {
    'folke/snacks.nvim',
    lazy = false,
    priority = 1000,
    opts = {},
    keys = {
      {'<leader>bd', function() Snacks.bufdelete() end, desc = 'Delete buffer'},
      {'<leader>bo', function() Snacks.bufdelete.other() end, desc = 'Delete other buffers'},
    },
  },
}
