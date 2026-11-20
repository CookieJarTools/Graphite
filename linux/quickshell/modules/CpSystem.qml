// Control Panel: System. What the computer is and Graphite Desk's version, the way to its
// storage (CpStorage.qml), Windows alongside it (installing it, or restarting into it), and a
// way to reload the desktop.
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.config
import qs.services

ColumnLayout {
    id: page

    spacing: 0

    CpSection {
        title: "About"

        CpRow {
            glyph: "computer-symbolic"
            label: Machine.about.host || "This computer"
            hint: Machine.about.model || ""
        }

        CpRow {
            label: "Processor"
            hint: (Machine.about.cpu || "") + (Machine.about.cores ? ", " + Machine.about.cores + " threads" : "")
        }

        CpRow {
            label: "Memory"
            hint: (Machine.about.memory || "?") + " GB"
        }

        CpRow {
            label: "Graphics"
            hint: (Machine.about.gpu || "").split(";").join("\n")
        }

        CpRow {
            label: "Graphite"
            hint: "Version " + (Machine.about.version || "?") + " on Arch Linux (kernel " + (Machine.about.kernel || "?") + ")"
        }
    }

    CpSection {
        title: "Storage"

        CpRow {
            glyph: "drive-harddisk-system-symbolic"
            label: "Storage and clean-up"
            hint: "What's taking up space on your drives, and what can go"
            opens: true
            onClicked: ShellState.settingsPage = "storage"
        }
    }

    // Windows alongside Graphite (windows/install-windows.sh), or a restart into it once it's in.
    CpSection {
        title: "Windows"

        CpRow {
            visible: !Search.windowsInstalled
            glyph: "system-software-install-symbolic"
            label: "Install Windows"
            hint: "For games whose anti-cheat won't run on Linux. Makes a USB stick of Windows Setup (8 GB or more) and restarts into it."
            PillButton {
                text: "Install"
                onClicked: Search.installWindows()
            }
        }

        CpRow {
            id: windowsRow
            property bool confirming: false
            visible: Search.windowsInstalled
            glyph: "computer-symbolic"
            label: "Restart into Windows"
            hint: "Starts Windows this once. Its desktop has a Return to Linux button."
            PillButton {
                text: windowsRow.confirming ? "Restart now" : "Restart"
                onClicked: {
                    if (!windowsRow.confirming) {
                        windowsRow.confirming = true;
                        confirmTimeout.restart();
                        return;
                    }
                    Search.power("windows");
                }
            }
            Timer {
                id: confirmTimeout
                interval: 3000
                onTriggered: windowsRow.confirming = false
            }
        }
    }

    CpSection {
        title: "Desktop"

        CpRow {
            label: "Reload the desktop"
            hint: "Restarts the taskbar and menus. Try this if something looks wrong."
            PillButton {
                text: "Reload"
                onClicked: Quickshell.reload(true)
            }
        }
    }
}
