#!/bin/bash

if [ "$SENDER" = "front_app_switched" ]; then
    source "$CONFIG_DIR/helpers/icon_map.sh"
    app_icon "$INFO"
    sketchybar --set "$NAME" label="$INFO" icon="$icon_result"
fi
