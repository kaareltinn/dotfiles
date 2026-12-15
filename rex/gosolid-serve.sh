#!/bin/sh
# Runs a GoSolid worktree's backend or frontend in its tab of a session made by the gosolid_worktree
# action (gosolid_worktree.lua), from the worktree root, and names the tab after the port the server
# listens on (backend:5002, frontend:8081).
#   gosolid-serve.sh backend [run_dev.sh options]   # such as --yes or --shared-db
#   gosolid-serve.sh frontend
# The frontend waits for the backend tab of its own session to listen and proxies to that port. Without
# the port, run_dev.sh --frontend proxies to the highest running backend, which may be another worktree's.

# Prints the first port in [$2, $2 + 100) that a program in block $1 listens on.
listening_port() {
  rex block call -b "$1" ports 2>/dev/null |
    jq -r --argjson low "$2" '[.ports[].port | select(. >= $low and . < $low + 100)] | first // empty'
}

# Names this tab "$1:<port>" once a program in it listens on a port in [$2, $2 + 100). Gives up when
# the server exits first: $$ is this script's pid, which the exec below hands to run_dev.sh.
name_tab_after_port() {
  (
    until port=$(listening_port "$REX_BLOCK" "$2") && [ -n "$port" ]; do
      kill -0 $$ 2>/dev/null || exit
      sleep 2
    done
    # The app shows the terminal's title in the tab; the window label names it for rex commands.
    printf '\033]2;%s\007' "$1:$port" > /dev/tty
    rex window rename "$1:$port"
  ) &
}

case "$1" in
  backend)
    shift
    name_tab_after_port backend 5001
    exec ./scripts/run_dev.sh --backend "$@"
    ;;
  frontend)
    echo 'Waiting for the backend tab to listen...'
    until backend_port=$(listening_port backend 5001) && [ -n "$backend_port" ]; do sleep 2; done
    name_tab_after_port frontend 8080
    exec ./scripts/run_dev.sh --frontend "$backend_port"
    ;;
  *)
    echo "usage: $0 backend [run_dev.sh options] | frontend" >&2
    exit 2
    ;;
esac
