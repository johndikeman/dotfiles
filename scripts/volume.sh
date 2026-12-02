#!/usr/bin/env bash
# Adjust output volume and show the quickshell/dunst OSD.
# usage: volume.sh up|down|mute [step-percent]
set -u

action="${1:-up}"
step="${2:-5}"

case "$action" in
  up)
    pamixer -i "$step"
    ;;
  down)
    pamixer -d "$step"
    ;;
  mute)
    pamixer -t
    ;;
  *)
    echo "usage: volume.sh up|down|mute [step-percent]" >&2
    exit 2
    ;;
esac

value="$(pamixer --get-volume)"
muted=0
if [ "$(pamixer --get-mute)" = "true" ]; then
  muted=1
fi

osd-helper.sh volume "$value" "$muted"
