-- Rex config. Link it into place with:
--   ln -sv ~/dotfiles/rex/init.lua ~/.config/rex/init.lua
-- Apply changes with `rex config reload`.

-- Modules live beside this file in dotfiles; Rex looks beside the ~/.config/rex/init.lua link instead.
package.path = package.path .. ';' .. os.getenv('HOME') .. '/dotfiles/rex/?.lua'
require('navigation')
require('gosolid_worktree')
require('pick_files')
-- The Rex server runs with launchd's PATH (/usr/bin:/bin:/usr/sbin:/sbin), which lacks ~/.local/bin.
require('kelpie').setup({ kelpie_bin = os.getenv('HOME') .. '/.local/bin/kelpie' })
rex.bind('cmd+s', 'kelpie_switch')
