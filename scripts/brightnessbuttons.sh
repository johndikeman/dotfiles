#!/usr/bin/env bash
# brightnessbuttons.sh <device> <delta 0..1>
# Examples:
#   brightnessbuttons.sh intel_backlight .1
#   brightnessbuttons.sh smc::kbd_backlight -.1
set -u

device="${1:?usage: brightnessbuttons.sh <device> <delta>}"
increment="${2:?usage: brightnessbuttons.sh <device> <delta>}"

current="$(brightnessctl --device="$device" get)"
max="$(brightnessctl --device="$device" max)"

step="$(awk -v max="$max" -v inc="$increment" 'BEGIN { printf "%.0f", max * inc }')"
if [ "$step" -eq 0 ]; then
  step=1
fi

new=$((current + step))
if [ "$new" -lt 0 ]; then
  new=0
fi
if [ "$new" -gt "$max" ]; then
  new="$max"
fi

brightnessctl --device="$device" set "$new" >/dev/null

percent="$(awk -v new="$new" -v max="$max" 'BEGIN { printf "%.0f", new / max * 100 }')"

kind="brightness"
case "$device" in
  *kbd*)
    kind="kbd-brightness"
    ;;
esac

osd-helper.sh "$kind" "$percent"
