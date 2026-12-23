#!/bin/bash
#
# One dot per Rex pane whose agent is blocked (icon, red), working (label, yellow) or
# done (agents_done, green), from the WORKING, BLOCKED and DONE counts that
# ~/.config/rex/agents.lua sends with rex_agents_changed.

# Other updates, such as the forced one at load, carry no counts
[ "$SENDER" = "rex_agents_changed" ] || exit 0

dots() { printf '%*s' "${1:-0}" '' | sed 's/ /●/g'; }
on() { (( ${1:-0} > 0 )) && echo on || echo off; }

sketchybar --set "$NAME" drawing="$(on $((WORKING + BLOCKED)))" \
    icon="$(dots "$BLOCKED")" icon.drawing="$(on "$BLOCKED")" \
    label="$(dots "$WORKING")" label.drawing="$(on "$WORKING")" \
    --set agents_done drawing="$(on "$DONE")" label="$(dots "$DONE")"
