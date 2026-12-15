#!/bin/sh
# The Claude Code SessionStart hook (rex/claude-session-start-hook.sh), checked against the running Rex
# server: in a fresh session with one pane it asks the agent to name the session, and once the session
# has another pane it neither asks for a name nor says the Rex setup is out of date.
# Run from the dotfiles root:
#   sh rex/tests/session_start_hook_test.sh
# Exits 0 when every check passes, 1 otherwise.

hook="$PWD/rex/claude-session-start-hook.sh"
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

# Prints 0 when the hook's output for the session's first pane contains $1, 1 otherwise.
hook_says() {
  REX_BLOCK="$block" sh "$hook" </dev/null | grep -qF "$1"
  echo $?
}

cleanup() {
  [ -n "$session" ] && rex kill "$session" >/dev/null
}
trap cleanup EXIT

created=$(rex new "session-start-hook-test-$$" --json) || { echo "FAIL rex new: $created"; exit 1; }
session=$(printf '%s' "$created" | jq -er '.session_id') || exit 1
block=$(printf '%s' "$created" | jq -er '.initial_windows[0].block_ids[0]') || exit 1

check 'a one-pane session gets the Rex context' 0 "$(hook_says "REX_BLOCK=$block")"
check 'a one-pane session is to be named' 0 "$(hook_says 'Name the session')"
check 'a one-pane session gets no out-of-date note' 1 "$(hook_says 'out of date')"

rex split -s "$session" -b "$block" --focus=false --json >/dev/null || { echo 'FAIL rex split'; exit 1; }

check 'a session with another pane gets the Rex context' 0 "$(hook_says "REX_BLOCK=$block")"
check 'a session with another pane keeps its name' 1 "$(hook_says 'Name the session')"
check 'a session with another pane gets no out-of-date note' 1 "$(hook_says 'out of date')"

echo "$passes passed, $failures failed"
[ $failures -eq 0 ]
