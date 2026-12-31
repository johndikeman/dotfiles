#!/usr/bin/env bash
# Smoke tests for controlcenter-status.sh. Uses mocked nmcli/bluetoothctl/pamixer
# so it can run anywhere without NetworkManager, BlueZ, or a running sound server.
set -euo pipefail

script="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/controlcenter-status.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mocks="$tmp/bin"
mkdir -p "$mocks"

cat >"$mocks/nmcli" <<'MOCK'
#!/usr/bin/env bash
case "$*" in
  "-t -f WIFI general") echo "${MOCK_WIFI_ENABLED:-disabled}" ;;
  "-t -f ACTIVE,SSID device wifi")
    if [ -n "${MOCK_WIFI_SSID:-}" ]; then
      printf 'yes:%s\nno:other\n' "$MOCK_WIFI_SSID"
    else
      printf 'no:other\n'
    fi
    ;;
esac
MOCK

cat >"$mocks/bluetoothctl" <<'MOCK'
#!/usr/bin/env bash
case "$*" in
  "show")
    if [ "${MOCK_BT_ENABLED:-0}" = 1 ]; then echo "Powered: yes"; else echo "Powered: no"; fi
    ;;
  "devices Connected")
    if [ -n "${MOCK_BT_DEVICE:-}" ]; then printf 'Device AA:BB:CC %s\n' "$MOCK_BT_DEVICE"; fi
    ;;
esac
MOCK

cat >"$mocks/pamixer" <<'MOCK'
#!/usr/bin/env bash
case "$1" in
  --get-volume) echo "${MOCK_VOLUME:-0}" ;;
  --get-mute) if [ "${MOCK_MUTED:-0}" = 1 ]; then echo true; else echo false; fi ;;
esac
MOCK

chmod +x "$mocks"/*

fail=0
check() {
  local name="$1" want="$2" got="$3"
  if [ "$want" = "$got" ]; then
    echo "ok - $name"
  else
    echo "not ok - $name: expected [$want], got [$got]" >&2
    fail=1
  fi
}

run() {
  PATH="$mocks:$PATH" bash "$script" "$@"
}

out="$(run)"
check "no services" '📵  🔇 0%' "$(jq -r .text <<<"$out")"
check "no services class" muted "$(jq -r .class <<<"$out")"

out="$(MOCK_WIFI_ENABLED=enabled MOCK_WIFI_SSID='home wifi' \
  MOCK_BT_ENABLED=1 MOCK_BT_DEVICE='Headphones' MOCK_VOLUME=73 run)"
check "connected text" '📶  🔗  🔊 73%' "$(jq -r .text <<<"$out")"
check "connected tooltip" $'wifi: home wifi\nbluetooth: Headphones\nvolume: 73%' "$(jq -r .tooltip <<<"$out")"

out="$(MOCK_VOLUME=0 MOCK_MUTED=1 run)"
check "muted" '📵  🔇 0%' "$(jq -r .text <<<"$out")"
check "muted class" muted "$(jq -r .class <<<"$out")"

# A quote/newline in an SSID must not break the JSON waybar parses.
out="$(MOCK_WIFI_ENABLED=enabled MOCK_WIFI_SSID=$'quote" and\nnewline' run)"
check "escaped json" 'ok' "$(jq -r 'if (.text | type) == "string" and (.tooltip | type) == "string" then "ok" else "bad" end' <<<"$out")"

exit "$fail"
