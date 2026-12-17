### Create symlinks
```
ln -sv ~/dotfiles/nvim/init.lua .config/nvim/init.lua
ln -sv ~/dotfiles/nvim/lua/ .config/nvim/lua/
ln -sv ~/dotfiles/snippets/ .config/nvim/mysnippets
ln -sv ~/dotfiles/.tmux.conf ~/.tmux.conf
ln -sv ~/dotfiles/claude/CLAUDE.md ~/.claude/CLAUDE.md
ln -sv ~/dotfiles/claude/commands ~/.claude/commands
ln -sv ~/dotfiles/claude/scripts ~/.claude/scripts
ln -sv ~/dotfiles/tmuxinator/ ~/.config/tmuxinator
ln -sv ~/dotfiles/herdr/config.toml ~/.config/herdr/config.toml
ln -sv ~/dotfiles/scripts/herdr-navigate ~/bin/herdr-navigate
ln -sv ~/dotfiles/rex/init.lua ~/.config/rex/init.lua
ln -sv ~/dotfiles/rex/claude-session-start-hook.sh ~/.claude/hooks/rex-session-start.sh
```

### Rex on a remote host
Each Rex server reads only its own `~/.config/rex/init.lua`, so a remote host needs one for
Ctrl-hjkl pane navigation. `rex/init.lua` loads macOS-only modules, so give the host a small file
instead, and run `rex config reload` on the host itself:
```
package.path = package.path .. ';' .. os.getenv('HOME') .. '/dotfiles/rex/?.lua'
require('navigation')
```
