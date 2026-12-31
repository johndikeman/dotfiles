#!/usr/bin/env bash
# Toggle the quickshell control center from waybar. If its IPC socket is stale
# or the service is not running, restart the service and open the panel.
set -u

if quickshell ipc -c control-center call controlCenter toggle >/dev/null 2>&1; then
  exit 0
fi

systemctl --user restart quickshell-control-center
sleep 0.5
quickshell ipc -c control-center call controlCenter open >/dev/null 2>&1 || true
