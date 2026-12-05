import Quickshell

// A small macOS-style floating island + control center, plus the tiny
// brightness/volume HUD.
ShellRoot {
    id: root

    OsdConfig { id: cfg }

    property bool controlCenterOpen: false

    Trigger {
        visible: cfg.controlCenterEnabled
        onToggled: root.controlCenterOpen = !root.controlCenterOpen
    }

    ControlCenter {
        shown: root.controlCenterOpen
        onDismissRequested: root.controlCenterOpen = false
        onToggleRequested: root.controlCenterOpen = !root.controlCenterOpen
    }

    Osd { }
}
