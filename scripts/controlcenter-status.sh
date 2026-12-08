#!/usr/bin/env bash
# Compact wifi / bluetooth / volume status for the waybar control-center module.
# Output is plain text so waybar can render it directly in the bar.
set -u

wifi_icon="📵"
wifi_tip="wifi disabled"

if command -v nmcli >/dev/null 2>&1; then
  if nmcli -t -f WIFI general 2>/dev/null | grep -qx 'enabled'; then
    ssid="$(
      nmcli -t -f ACTIVE,SSID device wifi 2>/dev/null |
        awk -F: '$1 == "yes" { print $2; exit }'
    )"
    if [ -n "$ssid" ]; then
      wifi_icon="📶"
      wifi_tip="wifi: $ssid"
    else
      wifi_icon="📶"
      wifi_tip="wifi on"
    fi
  fi
fi

bt_icon=""
bt_tip="bluetooth off"
if command -v bluetoothctl >/dev/null 2>&1; then
  if bluetoothctl show 2>/dev/null | grep -q 'Powered: yes'; then
    connected="$(
      bluetoothctl devices Connected 2>/dev/null |
        head -n 1 |
        sed -e 's/^Device [^ ]* //'
    )"
    if [ -n "$connected" ]; then
      bt_icon="🔗"
      bt_tip="bluetooth: $connected"
    else
      bt_icon="ᛒ"
      bt_tip="bluetooth on"
    fi
  fi
fi

volume=0
muted=0
if command -v pamixer >/dev/null 2>&1; then
  volume="$(pamixer --get-volume 2>/dev/null || echo 0)"
  case "$volume" in
    '' | *[!0-9]*) volume=0 ;;
  esac
  if [ "$(pamixer --get-mute 2>/dev/null || echo false)" = "true" ] ||
    [ "$volume" -eq 0 ]; then
    muted=1
  fi
fi

if [ "$muted" -eq 1 ]; then
  volume_icon="🔇"
elif [ "$volume" -lt 50 ]; then
  volume_icon="🔉"
else
  volume_icon="🔊"
fi

text="$wifi_icon"
if [ -n "$bt_icon" ]; then
  text="$text  $bt_icon"
fi
text="$text  $volume_icon $volume%"

tooltip="$wifi_tip
$bt_tip
volume: $volume%"
class="normal"
if [ "$muted" -eq 1 ]; then
  class="muted"
fi

jq -cn \
  --arg text "$text" \
  --arg tooltip "$tooltip" \
  --arg class "$class" \
  '{text: $text, tooltip: $tooltip, class: $class}'
