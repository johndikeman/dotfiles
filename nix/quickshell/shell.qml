import Quickshell
import Quickshell.Hyprland

// macOS-style control center, plus the tiny brightness/volume HUD.
// The bar entry lives in waybar (custom/controlcenter); this shell only owns
// the animated panel and the OSD.
ShellRoot {
    id: root

    OsdConfig { id: cfg }

    property bool controlCenterOpen: false
    readonly property bool controlCenterEnabled: cfg.controlCenterEnabled
    readonly property bool fullscreen: !!Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.hasFullscreen

    onFullscreenChanged: if (fullscreen) root.controlCenterOpen = false

    ControlCenter {
        shown: root.controlCenterEnabled && root.controlCenterOpen && !root.fullscreen
        onDismissRequested: root.controlCenterOpen = false
        onToggleRequested: if (root.controlCenterEnabled && !root.fullscreen)
            root.controlCenterOpen = !root.controlCenterOpen
    }

    Osd { }
}
