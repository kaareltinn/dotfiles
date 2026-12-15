-- GoSolid worktrees: a git worktree under .worktrees/ with its own Rex session of four tabs
-- (editor, terminal, backend, frontend). scripts/run_dev.sh in the gosolid repo owns deps, ports
-- and the per-worktree database, so this only creates the worktree and lays out the session.

local repo = os.getenv('HOME') .. '/projects/soldera/gosolid'
local serve_script = os.getenv('HOME') .. '/dotfiles/rex/gosolid-serve.sh'
local shell = 'com.superlogical.terminal.shell'

-- Commands run in the Rex server's environment, which needn't have the login shell's PATH.
-- run_dev.sh --status needs docker and lsof.
local path = '/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin'

local backend_options = {
  isolated = '--yes',
  shared = '--shared-db',
}

local function run(argv, cwd)
  local result, err = rex.exec(argv, { cwd = cwd or repo, env = { PATH = path }, timeout = 25 })
  if result == nil then error(err, 0) end
  return result
end

local function must_run(argv, cwd)
  local result = run(argv, cwd)
  if not result.ok then
    local output = result.stderr ~= '' and result.stderr or result.stdout
    error(table.concat(argv, ' ') .. ': ' .. output, 0)
  end
  return result.stdout
end

-- The lines `run_dev.sh --status` prints in cwd, without colors or the [INFO] tag.
local function status_lines(cwd, shared)
  local argv = { './scripts/run_dev.sh', '--status' }
  if shared then table.insert(argv, '--shared-db') end
  local result = run(argv, cwd)
  local output = (result.stdout .. result.stderr):gsub('\27%[[%d;]*m', '')
  local lines = {}
  for line in output:gmatch('[^\n]+') do
    line = line:gsub('^%s+', ''):gsub('^%[INFO%]%s*', '')
    if line ~= '' then table.insert(lines, line) end
  end
  return lines
end

-- Status lines keyed by their label, such as Backend = "5001 5002".
local function status_fields(lines)
  local fields = {}
  for _, line in ipairs(lines) do
    local key, value = line:match('^([%w ]+):%s+(.*)$')
    if key ~= nil then fields[key] = value end
  end
  return fields
end

-- Returns nil when the person cancels, so the action stops without an error.
local function ask_text(given, prompt)
  if given ~= nil then return given end
  local answer, why = rex.ui.input(prompt)
  if answer == nil and why ~= 'cancelled' then error('prompt ' .. prompt.title .. ': ' .. why, 0) end
  return answer
end

local function ask_database(given, worktree)
  if given ~= nil then return given end
  local fields = status_fields(status_lines(repo, true))
  local answer, why = rex.ui.pick{
    title = 'Database for ' .. worktree .. ' · backends ' .. (fields['Backend'] or '?')
      .. ' · frontends ' .. (fields['Frontend'] or '?'),
    items = {
      { id = 'isolated', title = 'Isolated database', icon = 'database',
        subtitle = 'Own database cloned from storage/dump.pgcustom; the first start takes a few minutes' },
      { id = 'shared', title = 'Shared database', icon = 'database', subtitle = fields['Database'] },
    },
  }
  if answer == nil and why ~= 'cancelled' then error('database prompt: ' .. why, 0) end
  return answer
end

local function session_exists(label)
  local listed, err = rex.call('session.list')
  if listed == nil then error(err, 0) end
  for _, session in ipairs(listed.sessions) do
    if session.label == label then return true end
  end
  return false
end

local function branch_exists(branch)
  return run({ 'git', 'rev-parse', '--verify', '--quiet', 'refs/heads/' .. branch }).ok
    or run({ 'git', 'rev-parse', '--verify', '--quiet', 'refs/remotes/origin/' .. branch }).ok
end

-- Checks out an existing local or origin branch, or starts a new one off local main.
local function add_worktree(branch, worktree_path)
  if branch_exists(branch) then
    must_run({ 'git', 'worktree', 'add', worktree_path, branch })
  else
    must_run({ 'git', 'worktree', 'add', '-b', branch, worktree_path, 'main' })
  end
end

local function tab(label, cwd, input)
  return {
    window_label = label,
    layout = { block = { flavor = shell, label = label, options = { cwd = cwd, initial_input = input } } },
  }
end

-- The server tabs run gosolid-serve.sh, which names each tab after its port once the server listens.
local function create_session(worktree, worktree_path, database)
  local created, err = rex.call('session.create', {
    label = worktree,
    initial_windows = {
      tab('editor', worktree_path, 'nvim .\r'),
      tab('terminal', worktree_path, nil),
      tab('backend', worktree_path, serve_script .. ' backend ' .. backend_options[database] .. '\r'),
      tab('frontend', worktree_path, serve_script .. ' frontend\r'),
    },
  })
  if created == nil then error(err, 0) end
  local editor_window = created.initial_windows[1].window_id
  local _, focus_err = rex.call('session.focus_window', { session_id = created.session_id, window_id = editor_window })
  if focus_err ~= nil then error(focus_err, 0) end
  return created.session_id, editor_window
end

rex.action{
  name = 'gosolid_worktree',
  title = 'GoSolid: New Worktree…',
  description = 'Create a gosolid worktree under .worktrees/ and a Rex session with editor, terminal, backend and frontend tabs',
  category = 'GoSolid',
  keywords = 'worktree branch session dev',
  args = { branch = 'string?', worktree = 'string?', db = 'string?' },
  run = function(ctx, args)
    local branch = ask_text(args.branch, { title = 'Branch', placeholder = 'DEV-123-short-slug', confirm = 'Next' })
    if branch == nil then return end
    if not run({ 'git', 'check-ref-format', '--branch', branch }).ok then error('not a valid branch name: ' .. branch, 0) end

    -- A caller that names the branch gets a worktree of the same name without being asked.
    local worktree = args.worktree
    if worktree == nil and args.branch ~= nil then worktree = branch end
    worktree = ask_text(worktree, { title = 'Worktree and session name', value = branch, confirm = 'Next' })
    if worktree == nil then return end
    if not worktree:match('^[%w._/-]+$') or worktree:find('..', 1, true) then
      error('worktree name may only hold letters, digits, ., _, - and /: ' .. worktree, 0)
    end

    local worktree_path = repo .. '/.worktrees/' .. worktree
    if run({ 'test', '-e', worktree_path }).ok then error('worktree ' .. worktree_path .. ' already exists', 0) end
    if session_exists(worktree) then error('a Rex session named ' .. worktree .. ' already exists', 0) end

    local database = ask_database(args.db, worktree)
    if database == nil then return end
    if backend_options[database] == nil then error('db must be isolated or shared, not ' .. database, 0) end

    add_worktree(branch, worktree_path)
    local session_id, editor_window = create_session(worktree, worktree_path, database)
    if ctx.origin == 'key' or ctx.origin == 'palette' then
      rex.client.queue('session.select', { session_id = session_id, window_id = editor_window })
    end
    return { session_id = session_id, worktree = worktree_path, branch = branch, db = database }
  end,
}

-- Every checkout of the repo, the main one first, from `git worktree list --porcelain`.
local function list_worktrees()
  local worktrees = {}
  for entry in (must_run({ 'git', 'worktree', 'list', '--porcelain' }) .. '\n'):gmatch('(.-)\n\n') do
    local worktree_path = entry:match('^worktree ([^\n]+)')
    if worktree_path ~= nil then
      table.insert(worktrees, {
        id = worktree_path,
        title = worktree_path:match('([^/]+)$'),
        subtitle = entry:match('\nbranch refs/heads/([^\n]+)') or 'detached',
        icon = 'branch',
      })
    end
  end
  return worktrees
end

rex.action{
  name = 'gosolid_worktree_status',
  title = 'GoSolid: Worktree Status…',
  description = 'Show run_dev.sh --status (running ports, database, DB URL) for a gosolid worktree',
  category = 'GoSolid',
  keywords = 'worktree status ports database run_dev',
  args = { worktree = 'string?' },
  run = function(ctx, args)
    local worktree_path = args.worktree
    if worktree_path == nil then
      local answer, why = rex.ui.pick{ title = 'Worktree', placeholder = 'Filter worktrees', items = list_worktrees() }
      if answer == nil then
        if why ~= 'cancelled' then error('worktree prompt: ' .. why, 0) end
        return
      end
      worktree_path = answer
    end

    local lines = status_lines(worktree_path, false)
    if ctx.origin == 'key' or ctx.origin == 'palette' then
      local items = {}
      for i, line in ipairs(lines) do table.insert(items, { id = tostring(i), title = line }) end
      rex.ui.pick{ title = 'run_dev.sh --status · ' .. worktree_path:match('([^/]+)$'), items = items, confirm = 'Close' }
    end
    return { worktree = worktree_path, status = lines }
  end,
}
