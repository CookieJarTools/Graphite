// Control Panel: Drivers. Whether the drivers are up to date (the driver updates among
// everything waiting, installed with it), what drives each part of the computer, NVIDIA's
// driver (back to the version before when a new one crashes, or held where it is), and firmware
// updates for the devices themselves.
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.config
import qs.services

ColumnLayout {
    id: page

    property bool showList: false
    property bool confirmRollback: false
    property bool showPackages: false
    readonly property var nvidia: Drivers.nvidia
    readonly property var kindNames: ({ graphics: "Graphics", network: "Network", sound: "Sound" })
    readonly property var kindGlyphs: ({ graphics: "video-display-symbolic", network: "network-wired-symbolic", sound: "audio-volume-high-symbolic" })

    spacing: 0

    Component.onCompleted: {
        if (Date.now() - Drivers.lastChecked > 10 * 60 * 1000) Drivers.check();
        if (Date.now() - Updates.lastChecked > 10 * 60 * 1000) Updates.check();
    }

    CpSection {
        CpRow {
            glyph: Updates.running ? "emblem-synchronizing-symbolic" : Drivers.updates.length > 0 ? "software-update-available-symbolic" : "emblem-ok-symbolic"
            label: Updates.running ? "Updating..."
                : Updates.checking || Drivers.checking ? "Checking for driver updates..."
                : Drivers.updates.length > 0 ? Drivers.updates.length + (Drivers.updates.length === 1 ? " driver update available" : " driver updates available")
                : "Your drivers are up to date"
            hint: Updates.running ? [Updates.system.state === "running" ? Updates.system.step : "", Updates.userStep].filter(part => part).join(" · ")
                : Drivers.updates.length > 0 ? "They install with the rest of the system's updates, so everything stays in step"
                : Updates.lastChecked ? "Last checked " + Qt.formatTime(new Date(Updates.lastChecked), "HH:mm") : ""
            opens: Drivers.updates.length > 0 && !Updates.running
            onClicked: page.showList = !page.showList

            PillButton {
                visible: !Updates.running
                text: "Check now"
                enabled: !Updates.checking && !Drivers.checking
                onClicked: {
                    Updates.check();
                    Drivers.check();
                }
            }

            PillButton {
                visible: !Updates.running && Updates.total > 0
                primary: true
                text: "Update now"
                onClicked: Updates.install()
            }

            below: [
                UiText {
                    Layout.fillWidth: true
                    visible: page.showList && Drivers.updates.length > 0
                    text: Drivers.updates.join("\n")
                    color: Theme.inkMuted
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.identifierSize
                    elide: Text.ElideNone
                }
            ]
        }

        CpRow {
            visible: (Drivers.restartNeeded || !!Updates.system.restart) && !Updates.running
            glyph: "system-reboot-symbolic"
            label: "Restart to finish"
            hint: "The new drivers are used from the next start"

            PillButton {
                primary: true
                text: "Restart now"
                onClicked: Drivers.restart()
            }
        }
    }

    UiText {
        Layout.fillWidth: true
        Layout.topMargin: Theme.space3
        visible: Drivers.message.length > 0
        text: Drivers.message
        color: Theme.inkMuted
        font.pixelSize: Theme.hintSize
        wrapMode: Text.WordWrap
    }

    // ---------- NVIDIA ----------

    CpSection {
        title: "NVIDIA graphics driver"
        visible: page.nvidia !== null

        CpRow {
            glyph: "video-display-symbolic"
            label: page.nvidia ? "Version " + page.nvidia.version : ""
            hint: page.nvidia && page.nvidia.held ? "Held: updates leave it as it is" : "Updates bring NVIDIA's newest driver"
        }

        CpRow {
            visible: Drivers.crash !== null
            glyph: "dialog-warning-symbolic"
            label: "The graphics driver crashed " + (Drivers.crash ? Qt.formatDateTime(Drivers.crash.time, "d MMM, HH:mm") : "")
            hint: Drivers.crash ? Drivers.crash.words : ""
        }

        CpRow {
            visible: !!page.nvidia && page.nvidia.previous.length > 0
            glyph: "edit-undo-symbolic"
            label: page.confirmRollback ? "Go back to " + (page.nvidia ? page.nvidia.previous : "") + "?" : "Go back to the driver before"
            hint: page.confirmRollback
                ? "Puts version " + (page.nvidia ? page.nvidia.previous : "") + " back, with the kernel it was made for, and holds both until you let go. Restart afterwards."
                : "If the computer crashes since the driver updated, version " + (page.nvidia ? page.nvidia.previous : "") + " may work better"

            PillButton {
                visible: page.confirmRollback && Drivers.busy !== "rollback"
                text: "Cancel"
                onClicked: page.confirmRollback = false
            }

            PillButton {
                primary: page.confirmRollback
                text: Drivers.busy === "rollback" ? "Going back..." : page.confirmRollback ? "Go back to " + (page.nvidia ? page.nvidia.previous : "") : "Go back"
                enabled: Drivers.busy === "" && !Updates.running
                onClicked: {
                    if (!page.confirmRollback) {
                        page.confirmRollback = true;
                        return;
                    }
                    page.confirmRollback = false;
                    Drivers.rollback();
                }
            }
        }

        CpRow {
            label: "Keep this driver"
            hint: "Updates skip NVIDIA's driver (and the kernel it's made for) until you turn this off"

            ToggleSwitch {
                on: !!page.nvidia && page.nvidia.held
                enabled: Drivers.busy === ""
                onToggled: Drivers.setHeld(!(page.nvidia && page.nvidia.held))
            }
        }
    }

    // ---------- firmware ----------

    CpSection {
        title: "Firmware"

        CpRow {
            visible: !Drivers.fwupd
            glyph: "emblem-system-symbolic"
            label: "Firmware updates"
            hint: "Updates for the devices themselves, from their makers (fwupd)"

            PillButton {
                primary: true
                text: Drivers.busy === "fwupd" ? "Setting up..." : "Set up"
                enabled: Drivers.busy === ""
                onClicked: Drivers.setUpFirmwareUpdates()
            }
        }

        CpRow {
            visible: Drivers.fwupd
            glyph: Drivers.firmware.length > 0 ? "software-update-available-symbolic" : "emblem-ok-symbolic"
            label: Drivers.firmware.length > 0
                ? Drivers.firmware.length + (Drivers.firmware.length === 1 ? " firmware update available" : " firmware updates available")
                : "Your firmware is up to date"
            hint: "Updates for the devices themselves, from their makers"

            PillButton {
                visible: Drivers.firmware.length > 0
                primary: true
                text: Drivers.busy === "firmware" ? "Updating..." : "Update firmware"
                enabled: Drivers.busy === ""
                onClicked: Drivers.updateFirmware()
            }
        }

        Repeater {
            model: Drivers.firmware

            CpRow {
                required property var modelData
                glyph: "emblem-system-symbolic"
                label: modelData.device + " · " + modelData.current + " → " + modelData.next
                hint: modelData.summary
            }
        }
    }

    // ---------- devices ----------

    CpSection {
        title: "Devices"
        visible: Drivers.devices.length > 0

        Repeater {
            model: Drivers.devices

            CpRow {
                required property var modelData
                glyph: page.kindGlyphs[modelData.kind] || "computer-symbolic"
                label: modelData.name
                hint: (page.kindNames[modelData.kind] || "") + " · " + (modelData.driver ? "Driver: " + modelData.driver : "No driver in use")
            }
        }
    }

    CpSection {
        title: "Driver packages"
        visible: Object.keys(Drivers.packages).length > 0

        CpRow {
            label: Object.keys(Drivers.packages).length + " installed"
            hint: "The graphics drivers, the kernel, firmware files and microcode"
            opens: true
            onClicked: page.showPackages = !page.showPackages

            below: [
                UiText {
                    Layout.fillWidth: true
                    visible: page.showPackages
                    text: Object.keys(Drivers.packages).sort().map(name => name + " " + Drivers.packages[name]).join("\n")
                    color: Theme.inkMuted
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.identifierSize
                    elide: Text.ElideNone
                }
            ]
        }
    }
}
