#!/usr/bin/env bash
# Show a brightness/volume update on the quickshell OSD. If quickshell is not
# running (or not installed) fall back to a themed dunst notification with a
# progress bar.
set -u

kind="${1:-}"
value="${2:-0}"
muted="${3:-0}"

case "$kind" in
  brightness)
    icon="☀"
    label="brightness"
    ;;
  kbd-brightness)
    icon="⌨"
    label="keyboard"
    ;;
  volume)
    label="volume"
    ;;
  *)
    icon="•"
    label="$kind"
    ;;
esac

# The OSD is preferred: it is bigger, animated and position-configurable.
if command -v quickshell >/dev/null 2>&1; then
  if quickshell ipc -c control-center call osd show "$kind" "$value" "$muted" >/dev/null 2>&1; then
    exit 0
  fi
fi

if command -v notify-send >/dev/null 2>&1; then
  if [ "$kind" = "volume" ]; then
    if [ "$muted" = "1" ]; then
      icon="🔇"
    elif [ "$value" -eq 0 ]; then
      icon="🔈"
    elif [ "$value" -lt 50 ]; then
      icon="🔉"
    else
      icon="🔊"
    fi
  fi

  notify-send \
    -a osd \
    -u low \
    -t 1400 \
    -h "int:value:$value" \
    -h "string:x-dunst-stack-tag:osd-$kind" \
    "$icon $label $value%"
fi
