#!/bin/sh
# Claude Code SessionStart hook that prints Rex's context for the agent. It asks the agent to name the
# Rex session only when the agent's pane is the only block in it: a session with other panes or tabs is
# already in use, so it keeps the name it has.
# Linked as ~/.claude/hooks/rex-session-start.sh and run from ~/.claude/settings.json (see README.md).

blocks=$(rex block ls --json </dev/null 2>/dev/null | jq '.blocks | length' 2>/dev/null)

if [ "$blocks" = 1 ]; then
  exec rex __internal session-start --agent claude
fi

# With naming turned off, Rex also says the agent's Rex setup is out of date and should be updated
# with `rex skill setup`, even when `rex skill status` reports it current. Drop that paragraph.
rex __internal session-start --agent claude --feature-session-naming=false |
  awk -v RS= -v ORS='\n\n' '!/^The Rex setup for this agent is out of date/'
