#!/bin/sh
# Ctrl-hjkl navigation between Rex panes and nvim splits, checked against the running Rex
# server in a throwaway session (your own sessions and focus are left alone).
# Keys go through the config the server has loaded, so link rex/init.lua into place and run
# `rex config reload` first (see README.md).
# Run from the dotfiles root:
#   sh rex/tests/navigation_test.sh
# Exits 0 when every check passes, 1 otherwise.

nvim_bin="${NVIM_BIN:-$(command -v nvim || echo "$HOME/bin/nvim-macos-arm64/bin/nvim")}"
nvim_socket="$(mktemp -u)"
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

focused_block() {
  rex session inspect "$session" --json \
    | jq -r '.active_window_id as $w | .windows[] | select(.window_id == $w) | .focused_block_id'
}

# Waits up to 5 seconds for focus to land on a block, since nvim hands off focus asynchronously.
wait_for_focus() {
  i=0
  while [ "$(focused_block)" != "$1" ] && [ $i -lt 50 ]; do
    sleep 0.1
    i=$((i + 1))
  done
  focused_block
}

nvim_reported() {
  rex block call -s "$session" -b "$1" program_status | jq -r '[.records[] | select(.app == "nvim")] | length > 0'
}

wait_for_nvim_reported() {
  i=0
  while [ "$(nvim_reported "$1")" != "$2" ] && [ $i -lt 100 ]; do
    sleep 0.1
    i=$((i + 1))
  done
  nvim_reported "$1"
}

nvim_window() {
  "$nvim_bin" --server "$nvim_socket" --remote-expr 'winnr()'
}

# Presses ctrl+h/j/k/l in the session's focused pane, giving Rex's key bindings the first chance at it.
navigate() {
  case "$1" in
    left) letter=h ;;
    down) letter=j ;;
    up) letter=k ;;
    right) letter=l ;;
  esac
  codepoint=$(printf '%d' "'$letter")
  rex api call -s "$session" client.key \
    "{\"key\":{\"key\":\"key_$letter\",\"mods\":\"ctrl\",\"consumed_mods\":\"\",\"text\":\"\",\"unshifted_codepoint\":$codepoint,\"composing\":false,\"action\":\"press\"}}" >/dev/null
}

if ! rex keymap | grep -q 'ctrl+h'; then
  echo 'Rex has no ctrl+h binding loaded. Link rex/init.lua and run `rex config reload` first.'
  exit 1
fi

created=$(rex new rex-navigation-test -c "$PWD" --json) || exit 1
session=$(printf '%s' "$created" | jq -er '.session_id') || exit 1
trap 'rex kill "$session" >/dev/null' EXIT

# Layout: shell | shell running nvim with two vertical splits | shell
left=$(printf '%s' "$created" | jq -er '.initial_windows[0].block_ids[0]')
middle=$(rex split -s "$session" -b "$left" --split=right --json -c "$PWD" | jq -er '.block_ids[0]')
right=$(rex split -s "$session" -b "$middle" --split=right --json -c "$PWD" | jq -er '.block_ids[0]')
sleep 1
rex send -s "$session" -b "$middle" "$nvim_bin --listen $nvim_socket -c vsplit -c 'wincmd t'"
rex send-key -s "$session" -b "$middle" enter
check 'nvim reports itself to Rex' true "$(wait_for_nvim_reported "$middle" true)"

rex focus -s "$session" "$left"

# Shell pane: Rex moves focus
navigate right
check 'right from a shell pane focuses the nvim pane' "$middle" "$(focused_block)"
check 'nvim starts in its left split' 1 "$(nvim_window)"

# nvim pane: the key goes to nvim, which moves between its splits
navigate right
check 'right in nvim moves to its right split' 2 "$(nvim_window)"
check 'right in nvim keeps Rex focus on the nvim pane' "$middle" "$(focused_block)"

# nvim edge split: nvim hands focus back to Rex
navigate right
check 'right from the edge nvim split focuses the next Rex pane' "$right" "$(wait_for_focus "$right")"

navigate left
check 'left from a shell pane focuses the nvim pane' "$middle" "$(focused_block)"
navigate left
check 'left in nvim moves to its left split' 1 "$(nvim_window)"
navigate left
check 'left from the edge nvim split focuses the previous Rex pane' "$left" "$(wait_for_focus "$left")"

# After nvim quits, its pane is a plain shell again
"$nvim_bin" --server "$nvim_socket" --remote-send '<C-\><C-n>:qa!<CR>' 2>/dev/null
check 'nvim clears its report when it quits' false "$(wait_for_nvim_reported "$middle" false)"
rex focus -s "$session" "$middle"
navigate right
check 'right from the pane nvim left focuses the next Rex pane' "$right" "$(focused_block)"

echo
echo "$passes passed, $failures failed"
[ $failures -eq 0 ]
