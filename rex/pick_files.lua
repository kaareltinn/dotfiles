-- File picker: floats ~/bin/pick-files (fzf over fd, with a bat preview) over a terminal, started in
-- that terminal's directory. pick-files types the picked paths, relative to the git root, into the
-- terminal, which it finds through PICK_FILES_TARGET_BLOCK.

local terminal = 'com.superlogical.terminal'
local pick_files = os.getenv('HOME') .. '/bin/pick-files'

-- The directory the terminal's program last reported, as a path, or nil if it reported none.
-- Shells report a file:// URL (OSC 7) with the path percent-encoded; other programs a plain path.
local function terminal_dir(block_id)
  local reported, err = rex.block.call(terminal, 'pwd', { block_id = block_id })
  if reported == nil then error(err, 0) end
  if reported.pwd == nil then return nil end
  local path = reported.pwd:gsub('^file://[^/]*', '')
  return (path:gsub('%%(%x%x)', function(hex) return string.char(tonumber(hex, 16)) end))
end

rex.action{
  name = 'pick_files',
  title = 'Pick Files…',
  description = 'Pick files with fzf in a floating pane and type their paths, relative to the git root, into the terminal',
  category = 'Files',
  keywords = 'fzf files paths picker',
  args = { block = 'string?' },
  run = function(ctx, args)
    local target = args.block or ctx.block_id
    if target == nil then error('pick_files needs a terminal to type the paths into', 0) end
    local dir = terminal_dir(target)
    if dir == nil then error('the terminal has not reported its working directory', 0) end

    local opened, err = rex.session.new_layer{
      bounds = { 0.1, 0.1, 0.8, 0.8 },
      focus = true,
      layout = rex.layout.block{
        flavor = 'com.superlogical.terminal.shell',
        options = { command = { pick_files }, cwd = dir, env = { PICK_FILES_TARGET_BLOCK = target } },
      },
    }
    if opened == nil then error(err, 0) end
    return { block_id = opened.block_ids[1] }
  end,
}

rex.bind('ctrl+a>g', 'pick_files')
-- Ctrl+A now starts a sequence, so pressing it twice sends one to the terminal, like tmux's send-prefix.
rex.bind('ctrl+a>ctrl+a', 'pane.send_key', { key = 'ctrl+a' })
