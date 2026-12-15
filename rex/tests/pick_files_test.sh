#!/bin/sh
# The pick_files action (ctrl+a>g), checked end to end against the running Rex server in a
# throwaway session: a shell sits in a subdirectory of a temp git repo whose path has a space,
# the action floats pick-files over it, and the picked paths are typed at the shell's prompt
# relative to the git root.
# The action comes from the config the server has loaded, so link rex/init.lua into place and
# run `rex config reload` first (see README.md).
# Run from the dotfiles root:
#   sh rex/tests/pick_files_test.sh
# Exits 0 when every check passes, 1 otherwise.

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

if ! rex actions | grep -q 'pick_files '; then
  echo 'Rex has no pick_files action loaded. Link rex/init.lua and run `rex config reload` first.'
  exit 1
fi

tmp=$(mktemp -d)
repo="$tmp/pick files repo"
mkdir -p "$repo/sub/deep"
git -C "$repo" init -q
touch "$repo/sub/deep/needle-one.txt" "$repo/sub/needle-two.txt" "$repo/sub/haystack.txt"

cleanup() {
  [ -n "$session" ] && rex kill "$session" >/dev/null
  rm -rf "$tmp"
}
trap cleanup EXIT

created=$(rex new pick-files-test -c "$repo/sub" --json) || { echo "FAIL rex new: $created"; exit 1; }
session=$(printf '%s' "$created" | jq -er '.session_id') || exit 1
shell_block=$(printf '%s' "$created" | jq -er '.initial_windows[0].block_ids[0]') || exit 1

focused_block() {
  rex session inspect "$session" --json \
    | jq -r '.active_window_id as $w | .windows[] | select(.window_id == $w) | .focused_block_id'
}

floating_layers() {
  rex session inspect "$session" --json | jq '[.windows[].layers[] | select(.kind == "floating")] | length'
}

prompt_line() {
  rex capture -s "$session" -b "$shell_block" --trim | tail -n 1
}

# Waits up to 10 seconds for the shell to report its directory, which the action reads.
i=0
while ! rex block call -s "$session" -b "$shell_block" pwd | jq -e '.pwd' >/dev/null && [ $i -lt 100 ]; do
  sleep 0.1
  i=$((i + 1))
done

# Opens the picker over the shell and waits up to 10 seconds for fzf to list the files.
open_picker() {
  opened=$(rex do -s "$session" pick_files block="$shell_block" --json) || { echo "FAIL pick_files: $opened"; exit 1; }
  picker_block=$(printf '%s' "$opened" | jq -er '.block_id') || exit 1
  i=0
  while ! rex capture -s "$session" -b "$picker_block" --trim 2>/dev/null | grep -q 'haystack.txt' && [ $i -lt 100 ]; do
    sleep 0.1
    i=$((i + 1))
  done
}

# Waits up to 5 seconds for the picker's floating layer to close.
wait_for_close() {
  i=0
  while [ "$(floating_layers)" != 0 ] && [ $i -lt 50 ]; do
    sleep 0.1
    i=$((i + 1))
  done
  floating_layers
}

open_picker
check 'the picker floats over the shell' 1 "$(floating_layers)"
check 'the picker takes focus' "$picker_block" "$(focused_block)"
rex send -s "$session" -b "$picker_block" 'needle'
sleep 0.3
rex send-key -s "$session" -b "$picker_block" tab
rex send-key -s "$session" -b "$picker_block" tab
rex send-key -s "$session" -b "$picker_block" enter
check 'picking closes the picker' 0 "$(wait_for_close)"
check 'focus returns to the shell' "$shell_block" "$(focused_block)"
sleep 0.3
line=$(prompt_line)
case "$line" in *sub/deep/needle-one.txt*) found_one=yes ;; *) found_one=no ;; esac
case "$line" in *sub/needle-two.txt*) found_two=yes ;; *) found_two=no ;; esac
check 'the first picked path is typed relative to the git root' yes "$found_one"
check 'the second picked path is typed relative to the git root' yes "$found_two"
case "$line" in *haystack*) typed_extra=yes ;; *) typed_extra=no ;; esac
check 'only the picked paths are typed' no "$typed_extra"

# Clear the prompt line, then cancel a second picker with Escape.
rex send-key -s "$session" -b "$shell_block" ctrl+u
sleep 0.2
before=$(prompt_line)
open_picker
rex send-key -s "$session" -b "$picker_block" escape
check 'escape closes the picker' 0 "$(wait_for_close)"
sleep 0.3
check 'escape types nothing' "$before" "$(prompt_line)"

echo "$passes passed, $failures failed"
[ "$failures" -eq 0 ]
