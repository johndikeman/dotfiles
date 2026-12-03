#!/usr/bin/env bash
# Collect read-only diagnostics for the nixos-macpro (MacBookPro11,x).
# Run with sudo so dmesg/journal and battery details are complete:
#   sudo macpro-health
set -uo pipefail

section() {
  printf '\n===== %s =====\n' "$*"
}

have() {
  command -v "$1" >/dev/null 2>&1
}

section "system"
date -Is
uname -a
cat /etc/os-release 2>/dev/null || true
cat /proc/cmdline 2>/dev/null || true

section "uptime / load"
uptime

section "firmware / board"
cat /sys/devices/virtual/dmi/id/board_vendor /sys/devices/virtual/dmi/id/board_name /sys/devices/virtual/dmi/id/product_name 2>/dev/null || true
cat /sys/class/dmi/id/product_version 2>/dev/null || true

section "cpu / throttling"
grep -m1 'model name' /proc/cpuinfo 2>/dev/null || true
if have lscpu; then lscpu | grep -Ei 'model name|mhz|max mhz|min mhz' || true; fi
for f in /sys/devices/system/cpu/cpu*/cpufreq/scaling_cur_freq; do
  [ -r "$f" ] && printf '%s %s kHz\n' "$f" "$(cat "$f")"
done 2>/dev/null | head -20
if have turbostat; then timeout 3 turbostat --quiet --show PkgWatt,Busy%,Bzy_MHz 2>/dev/null || true; fi

section "power supplies"
if have upower; then
  upower -e 2>/dev/null | while IFS= read -r dev; do
    case "$dev" in
      */battery_*|*/line_power_*|*/ac_*) printf '\n-- %s\n' "$dev"; upower -i "$dev" 2>/dev/null || true ;;
    esac
  done
else
  echo "upower not installed"
fi
for ps in /sys/class/power_supply/*; do
  [ -e "$ps" ] || continue
  printf '\n-- %s\n' "$ps"
  for f in type status present online capacity charge_now charge_full charge_full_design energy_now energy_full energy_full_design voltage_now voltage_min_design current_now power_now cycle_count health temperature capacity_level; do
    [ -r "$ps/$f" ] && printf '%-22s %s\n' "$f" "$(cat "$ps/$f")"
  done
done

section "recent power / thermal / apple kernel messages"
if have dmesg; then
  dmesg 2>/dev/null | grep -Ei 'apple|smc|battery|power|thermal|thunderbolt|brcm|bcm|nvrm|nvidia|gpu|pcie|usb.*error|over.?current' | tail -250 || true
fi

section "failures this boot"
if have journalctl; then
  journalctl -b -p warning --no-pager 2>/dev/null | tail -250 || true
  printf '\n-- failed units --\n'
  systemctl --failed --no-pager 2>/dev/null || true
fi

section "sensors"
if have sensors; then sensors 2>/dev/null || true; else echo "lm_sensors not installed"; fi
if [ -r /sys/class/thermal/thermal_zone0/temp ]; then
  printf 'thermal_zone0 %s\n' "$(cat /sys/class/thermal/thermal_zone0/temp)"
fi

section "fans"
if have sensors; then sensors 2>/dev/null | grep -Ei -A3 'fan' || true; fi
for hw in /sys/class/hwmon/hwmon*; do
  [ -r "$hw/name" ] || continue
  name="$(cat "$hw/name")"
  for f in "$hw"/fan*_input "$hw"/temp*_input; do
    [ -r "$f" ] && printf '%s %s %s\n' "$name" "$(basename "$f")" "$(cat "$f")"
  done
done 2>/dev/null | head -50

section "pci / usb"
if have lspci; then lspci -nnk 2>/dev/null || true; fi
if have lsusb; then lsusb 2>/dev/null || true; fi

section "disk / filesystem"
if have df; then df -hT / /boot 2>/dev/null || true; fi
if have findmnt; then findmnt -no SOURCE,FSTYPE,OPTIONS / /boot 2>/dev/null || true; fi

section "thermal throttle counters"
for f in /sys/devices/system/cpu/cpu*/thermal_throttle/*; do
  [ -r "$f" ] && printf '%s %s\n' "$f" "$(cat "$f")"
done 2>/dev/null | head -40

section "nvidia"
if have nvidia-smi; then nvidia-smi 2>&1 || true; fi
if [ -r /proc/driver/nvidia/version ]; then cat /proc/driver/nvidia/version; fi

section "done"
