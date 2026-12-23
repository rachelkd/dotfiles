#!/bin/bash

sketchybar --add item agents_done right \
           --set agents_done drawing=off \
                        padding_left=-4 \
                        icon.drawing=off \
                        label.padding_left=0 \
                        label.color="$ACCENT_COLOR_6" \
           --add item agents right \
           --set agents drawing=off \
                        icon.font="Iosevka:Medium:13.0" \
                        icon.color="$ACCENT_COLOR_4" \
                        label.padding_left=0 \
                        label.color="$ACCENT_COLOR_5" \
                        script="$PLUGIN_DIR/agents.sh" \
           --subscribe agents rex_agents_changed

# agents.lua runs this to hear when Rex saves which panes you have read
WATCH_DIR="$CONFIG_DIR/scripts/watch_file"
if [ ! -x "$WATCH_DIR/watch_file" ] || [ "$WATCH_DIR/watch_file.c" -nt "$WATCH_DIR/watch_file" ]; then
    (cd "$WATCH_DIR" && make)
fi

# agents.lua only sends counts that changed, so restart it to fill in the new bar
launchctl kickstart -k "gui/$UID/dev.rachel.rex-agents"
