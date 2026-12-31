# quickshell control center

A small macOS-style floating island in the top-right corner of the screen.
Click the control-center module in waybar (or press `SUPER+SHIFT+C`) and it
expands into a control center:

- wifi on/off + scan + connect (open, saved, WPA/WPA2/SAE password prompt)
- bluetooth on/off + scan, nearby/saved device list with battery, pair/connect,
  and a `use audio` action that makes a connected headset/speaker the default sink
- master output volume + mute
- output and input device pickers
- per-application volume and per-application output routing (move a stream to
  another sink with `pactl move-sink-input`)
- shortcuts to EasyEffects and pavucontrol
- a power tile that opens the same wofi power menu as before
- a night-light tile that starts/stops the `hyprsunset` systemd user service
- a small animated brightness/volume HUD (OSD) driven by the keyboard keys

## brightness / volume OSD

`Osd.qml` is a tiny non-focusable layer-shell overlay with an icon, label,
percentage and progress bar. It is driven through IPC:

```sh
quickshell ipc -c control-center call osd show volume 42 0
quickshell ipc -c control-center call osd show brightness 70 0
quickshell ipc -c control-center call osd show kbd-brightness 30 0
```

`scripts/osd-helper.sh` wraps that call and falls back to a themed dunst
notification with a progress bar when quickshell is not running. The
`brightnessbuttons.sh` and `volume.sh` scripts use it, so the `XF86` keys show
the HUD without any extra Hyprland bindings.

Position, timeout and margins are module options:

```nix
programs.quickshellControlCenter = {
  osd.position = "top-center"; # top-left/top-center/top-right/center/bottom-*
  osd.timeout = 1200;
  osd.margin = 24;
};
```

Set `programs.quickshellControlCenter.controlCenter.enable = false` on machines
that only want the HUD (e.g. a laptop without the full control-center button).
`hyprland.nix` then leaves waybar's regular `network` + `pulseaudio` modules in
place instead of the combined `custom/controlcenter` module.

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

This is intentionally a control center first. The trigger is a `custom/controlcenter`
module in waybar instead of its own always-on-top pill: waybar is a normal top
layer, so it (and the entry point) disappear behind fullscreen games like the
rest of the bar. The panel also closes itself when Hyprland reports a fullscreen
workspace.

With the module enabled, the bar entry replaces the old `pulseaudio`/`network`
modules with one compact wifi + bluetooth + volume readout. Left-click toggles
the panel; right-click opens pavucontrol. The next step would be to add a
full-width `PanelWindow` bar (workspaces, title, clock) and turn waybar off in
`hyprland.nix`.

## files

- `shell.qml` — `ShellRoot`, owns the open/closed + fullscreen state
- `ControlCenter.qml` — animated panel + IPC (`controlCenter toggle/open/close`)
- `Osd.qml` — brightness/volume HUD + IPC (`osd show/...`)
- `OsdConfig.qml.in` — generated OSD position/timeout config
- `Theme.qml.in` — base16 template filled by nix
- `components/` — tiles, sliders, wifi/bluetooth/audio sections

The waybar module is wired up in `../hyprland.nix`; its dynamic text comes from
`../../scripts/controlcenter-status.sh`. The script has a small mock-based smoke
test at `../../scripts/tests/controlcenter-status-test.sh` (run it with bash).
