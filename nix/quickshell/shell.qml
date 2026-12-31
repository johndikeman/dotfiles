import Quickshell
import Quickshell.Hyprland

// macOS-style control center, plus the tiny brightness/volume HUD.
// The bar entry is the moon module in waybar; this shell only owns
// the animated panel and the OSD.
ShellRoot {
    id: root

    OsdConfig { id: cfg }

    property bool controlCenterOpen: false
    readonly property bool controlCenterEnabled: cfg.controlCenterEnabled
    readonly property bool fullscreen: !!Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.hasFullscreen
    readonly property int activeWorkspaceId: Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : -1

    onFullscreenChanged: if (fullscreen) root.controlCenterOpen = false
    // Layer surfaces keep the workspace they were mapped on; close when
    // switching so the next open maps onto the workspace you're looking at.
    onActiveWorkspaceIdChanged: if (root.controlCenterOpen) root.controlCenterOpen = false

    ControlCenter {
        shown: root.controlCenterEnabled && root.controlCenterOpen && !root.fullscreen
        onDismissRequested: root.controlCenterOpen = false
        onToggleRequested: if (root.controlCenterEnabled && !root.fullscreen)
            root.controlCenterOpen = !root.controlCenterOpen
    }

    Osd { }
}
