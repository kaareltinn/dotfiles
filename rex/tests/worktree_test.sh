#!/bin/sh
# GoSolid worktree actions, checked end to end against the running Rex server and the real gosolid
# repo: creates a throwaway branch's worktree on the shared database, waits for its backend and
# frontend to listen, then tears everything down (session, worktree, branch).
# The actions come from the config the server has loaded, so link rex/init.lua into place and run
# `rex config reload` first (see README.md).
# Run from the dotfiles root:
#   sh rex/tests/worktree_test.sh
# Exits 0 when every check passes, 1 otherwise.

repo="$HOME/projects/soldera/gosolid"
branch="rex-worktree-test-$$"
worktree="$repo/.worktrees/$branch"
passes=0
failures=0

check() {
  name="$1"
  expected="$2"
  actual="$3"
  if [ "$expected" = "$actual" ]; then
    passes=$((passes + 1))
  else
    failures=$((failures + 1))
    echo "FAIL $name: expected $expected, got $actual"
  fi
}

window_labels() {
  rex session inspect "$session" --json | jq -r '[.windows[].label] | join(" ")'
}

# Waits up to 10 minutes for the backend and frontend tabs to be named after their ports.
wait_for_ports() {
  i=0
  while ! window_labels | grep -Eq '^editor terminal backend:[0-9]+ frontend:[0-9]+$' && [ $i -lt 300 ]; do
    sleep 2
    i=$((i + 1))
  done
  window_labels
}

if ! rex actions | grep -q 'gosolid_worktree '; then
  echo 'Rex has no gosolid_worktree action loaded. Link rex/init.lua and run `rex config reload` first.'
  exit 1
fi

cleanup() {
  [ -n "$session" ] && rex kill "$session" >/dev/null
  git -C "$repo" worktree remove --force "$worktree" 2>/dev/null
  git -C "$repo" branch -D "$branch" >/dev/null 2>&1
}
trap cleanup EXIT

created=$(rex do gosolid_worktree branch="$branch" db=shared --json) || { echo "FAIL gosolid_worktree: $created"; exit 1; }
session=$(printf '%s' "$created" | jq -er '.session_id') || exit 1

check 'the session is labeled after the worktree' "$branch" "$(rex session inspect "$session" --json | jq -r '.label')"
check 'the worktree checks out the new branch' "$branch" "$(git -C "$worktree" branch --show-current)"
check 'the new branch starts at main' "$(git -C "$repo" rev-parse main)" "$(git -C "$worktree" rev-parse HEAD)"
check 'the tabs start as editor, terminal, backend, frontend' 'editor terminal backend frontend' "$(window_labels)"
check 'the editor tab is active' editor \
  "$(rex session inspect "$session" --json | jq -r '.active_window_id as $w | .windows[] | select(.window_id == $w) | .label')"

labels=$(wait_for_ports)
check 'backend and frontend tabs are named after their ports' 0 \
  "$(printf '%s' "$labels" | grep -Eq '^editor terminal backend:[0-9]+ frontend:[0-9]+$'; echo $?)"
backend_port=$(printf '%s' "$labels" | sed -nE 's/.*backend:([0-9]+).*/\1/p')
frontend_port=$(printf '%s' "$labels" | sed -nE 's/.*frontend:([0-9]+).*/\1/p')
check 'the backend terminal title shows its port' "backend:$backend_port" "$(rex block call -s "$session" -b backend title | jq -r '.title')"
check 'the frontend terminal title shows its port' "frontend:$frontend_port" "$(rex block call -s "$session" -b frontend title | jq -r '.title')"
check 'the frontend answers on its port' 200 "$(curl -s -o /dev/null -w '%{http_code}' "http://localhost:$frontend_port/")"

again=$(rex do gosolid_worktree branch="$branch" db=shared --json 2>&1)
check 'a second run for the same worktree is refused' 0 "$(printf '%s' "$again" | grep -q 'already exists'; echo $?)"

echo "$passes passed, $failures failed"
[ $failures -eq 0 ]
