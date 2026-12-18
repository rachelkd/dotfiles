#!/bin/bash
#
# One dot per Rex pane whose agent is blocked (icon, red), working (label, yellow) or
# done (agents_done, green), from the "working blocked done" counts that
# ~/.config/rex/agents.lua writes.

read -r WORKING BLOCKED DONE 2>/dev/null < "${TMPDIR:-/tmp}/sketchybar_rex_agents"

dots() { printf '%*s' "${1:-0}" '' | sed 's/ /●/g'; }
on() { (( ${1:-0} > 0 )) && echo on || echo off; }

sketchybar --set "$NAME" drawing="$(on $((WORKING + BLOCKED)))" \
    icon="$(dots "$BLOCKED")" icon.drawing="$(on "$BLOCKED")" \
    label="$(dots "$WORKING")" label.drawing="$(on "$WORKING")" \
    --set agents_done drawing="$(on "$DONE")" label="$(dots "$DONE")"
