DISPLAY_NAMES=('logout' 'power off' 'reboot' 'suspend')
COMMANDS=('hyprshutdown' 'systemctl poweroff' 'systemctl reboot' 'systemctl suspend')

MENU_ITEMS=()
for i in "${!DISPLAY_NAMES[@]}"; do
  MENU_ITEMS+=("${DISPLAY_NAMES[i]}")
done

CHOICE=$(printf '%s\n' "${MENU_ITEMS[@]}" |
  wofi --show dmenu --prompt "power" --cache-file /dev/null \
    --location top_right --yoffset 40 --width 220 --height 250)

# Match selection and run command
for i in "${!DISPLAY_NAMES[@]}"; do
  if [[ "${DISPLAY_NAMES[i]}" == "$CHOICE" ]]; then
    eval "${COMMANDS[i]}"
    break
  fi
done
