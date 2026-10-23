return {
  {
    name = 'kelpie',
    dir = vim.fn.expand('~/projects/kelpie/priv/nvim');
    main = 'kelpie',
    opts = {
     command = vim.fn.expand('~/projects/kelpie/kelpie'),
     submit = false,
   },

   keys = {
     {
       '<leader>as',
       function()
         require('kelpie').send()
       end,
       mode = 'x',
       desc = 'Send selection to same-window Claude',
     },
     {
       '<leader>aS',
       function()
         require('kelpie').send({ pick = true })
       end,
       mode = 'x',
       desc = 'Send selection to chosen Claude',
     },
     {
       '<leader>ax',
       function()
         require('kelpie').send({ submit = true })
       end,
       mode = 'x',
       desc = 'Submit selection to Claude',
     },
   },
 },
}
