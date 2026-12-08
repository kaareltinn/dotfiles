map = require('config.mappings').map

map('t', '<C-o>', [[<C-\><C-n>]])

return {
  'vim-test/vim-test',
  keys = {
    {'<leader>tt', '<cmd>TestFile<CR>', desc = 'Test file'},
    {'<leader>tn', '<cmd>TestNearest<CR>', desc = 'Test nearest'},
    {'<leader>tl', '<cmd>TestLast<CR>', desc = 'Test last'},
    {'<leader>ta', '<cmd>TestSuite<CR>', desc = 'Test suite'},
  },
  init = function()
    vim.g['test#strategy'] = 'neovim'
    vim.g['test#neovim#term_position'] = '20'
    vim.g['test#ruby#rspec#executable'] = 'bundle exec rspec'
    vim.g['test#python#pytest#executable'] = 'pixi run pytest'
  end,
}
