import Quickshell

// A small macOS-style floating island + control center.
//
// The island lives under the top bar on the right and expands into a
// control center with wifi, audio, per-app volume and shortcuts.
ShellRoot {
    id: root

    property bool controlCenterOpen: false

    Trigger {
        onToggled: root.controlCenterOpen = !root.controlCenterOpen
    }

    ControlCenter {
        shown: root.controlCenterOpen
        onDismissRequested: root.controlCenterOpen = false
        onToggleRequested: root.controlCenterOpen = !root.controlCenterOpen
    }
}
