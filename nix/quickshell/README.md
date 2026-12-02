# quickshell control center

A small macOS-style floating island in the top-right corner of the screen.
Click the pill (or press `SUPER+SHIFT+C`) and it expands into a control center:

- wifi on/off + scan + connect (open, saved, WPA/WPA2/SAE password prompt)
- bluetooth on/off + scan, nearby/saved device list with battery, pair/connect,
  and a `use audio` action that makes a connected headset/speaker the default sink
- master output volume + mute
- output and input device pickers
- per-application volume and per-application output routing (move a stream to
  another sink with `pactl move-sink-input`)
- shortcuts to EasyEffects and pavucontrol

## integration

The home-manager module lives at `../quickshell.nix` and is imported by
`home.nix`:

```nix
imports = [
  ./nix/hyprland.nix
  ./nix/quickshell.nix
];

programs.quickshellControlCenter.enable = true;
```

It starts a `quickshell-control-center` systemd user service as part of
`hyprland-session.target` and installs the config under
`~/.config/quickshell/control-center`.

Colors come from the active nix-colors palette (`config.colorScheme.palette`),
so the existing `colorScheme = inputs.nix-colors.colorSchemes.chalk;` keeps
working. Pass `programs.quickshellControlCenter.colorScheme` to override it.

## running manually while iterating

```sh
quickshell -c control-center
# or directly from this directory:
quickshell -p ./nix/quickshell/shell.qml
```

The QML will hot-reload when files change.

## why quickshell

Waybar can do modules and popups, but it cannot do a single glassy animated
card with custom layouts, hover states and per-stream routing without a lot of
hacks. Quickshell is a Qt/QML layer-shell shell: real `PanelWindow`s, QML
animations, PipeWire/NetworkManager/Bluetooth/UPower services, and a plain
`~/.config/quickshell` config. It is in nixpkgs as `pkgs.quickshell` (0.3.2).

This is intentionally a control center first. The trigger pill is a small
top-right island, not a full waybar replacement yet; the next step would be to
add a full-width `PanelWindow` bar (workspaces, title, clock) and turn waybar
off in `hyprland.nix`.

## files

- `shell.qml` — `ShellRoot`, owns the open/closed state
- `Trigger.qml` — always-visible top-right pill
- `ControlCenter.qml` — animated panel + IPC (`controlCenter toggle/open/close`)
- `Theme.qml.in` — base16 template filled by nix
- `components/` — tiles, sliders, wifi/bluetooth/audio sections
