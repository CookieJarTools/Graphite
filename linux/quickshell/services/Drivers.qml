pragma Singleton
// Drivers: what drives each part of the computer (system/drivers.sh), the driver updates among
// everything Updates found, firmware updates from fwupd, and NVIDIA's driver: back to the
// version before when a new one crashes, held there, or let go (system/driver-rollback,
// through graphite-admin). Arch updates drivers with everything else (a driver alone would
// leave it out of step with the rest), so installing them is Updates' own install().

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string linux: Quickshell.shellDir + "/.."
    readonly property string admin: "pkexec /usr/local/lib/graphite/graphite-admin"

    property bool checking: false
    property var devices: []   // [{ kind: "graphics" | "network" | "sound", name, driver }]
    property var packages: ({}) // { name: version }
    property var nvidia: null   // { version, previous, held } when NVIDIA's driver is installed
    property var crash: null    // { time, words }: the graphics driver's last crash, lately
    property bool fwupd: false
    property var firmware: []   // [{ device, current, next, summary }]
    property double lastChecked: 0

    property string busy: ""     // "rollback", "hold", "release", "firmware", "fwupd"
    property string message: ""
    property bool restartNeeded: false

    // A driver's packages, as Updates lists what's waiting ("mesa 24.1-1 -> 24.2-1").
    readonly property var driverPattern: /^(nvidia(-open)?(-dkms)?|nvidia-utils|lib32-nvidia-utils|nvidia-settings|libva-nvidia-driver|egl-wayland|mesa|lib32-mesa|vulkan-(radeon|intel)|lib32-vulkan-(radeon|intel)|intel-media-driver|linux|linux-lts|linux-zen|linux-headers|linux-firmware.*|sof-firmware|intel-ucode|amd-ucode)$/
    readonly property var updates: Updates.packages.filter(line => driverPattern.test(line.split(" ")[0]))

    function check() {
        if (checking) return;
        checking = true;
        reader.running = true;
    }

    Process {
        id: reader
        command: ["bash", root.linux + "/system/drivers.sh"]
        stdout: StdioCollector {
            onStreamFinished: {
                const devices = [];
                const packages = {};
                const firmware = [];
                let nvidia = null;
                let crash = null;
                let fwupd = false;
                for (const line of this.text.split("\n")) {
                    const match = /^(\w+) (.*)$/.exec(line);
                    if (!match) continue;
                    const fields = match[2].split("|");
                    switch (match[1]) {
                    case "DEVICE":
                        devices.push({ kind: fields[0], name: fields[1] || "", driver: fields[2] || "" });
                        break;
                    case "PACKAGE":
                        packages[fields[0]] = fields[1] || "";
                        break;
                    case "NVIDIA":
                        nvidia = { version: fields[0], previous: fields[1] === "-" ? "" : fields[1], held: fields[2] === "held" };
                        break;
                    case "CRASH":
                        crash = { time: new Date(Number(fields[0]) * 1000), words: fields[1] || "" };
                        break;
                    case "FWUPD":
                        fwupd = fields[0] === "yes";
                        break;
                    case "FIRMWARE":
                        firmware.push({ device: fields[0], current: fields[1] || "", next: fields[2] || "", summary: fields[3] || "" });
                        break;
                    }
                }
                root.devices = devices;
                root.packages = packages;
                root.nvidia = nvidia;
                root.crash = crash;
                root.fwupd = fwupd;
                root.firmware = firmware;
                root.lastChecked = Date.now();
                root.checking = false;
            }
        }
    }

    // ---------- changes ----------

    function rollback() {
        run("rollback", `${Updates.partsFirst}; ${admin} driver-rollback`,
            "NVIDIA's driver is back to " + (nvidia ? nvidia.previous : "the version before") + ". Restart to use it.", true);
    }

    function setHeld(on) {
        run(on ? "hold" : "release", `${Updates.partsFirst}; ${admin} driver-hold ${on ? "on" : "off"}`,
            on ? "Updates will leave NVIDIA's driver as it is." : "The next update brings NVIDIA's newest driver.", false);
    }

    function updateFirmware() {
        run("firmware", `${Updates.partsFirst}; ${admin} firmware-update`,
            "Firmware updated. Some devices finish when the computer restarts.", true);
    }

    function setUpFirmwareUpdates() {
        run("fwupd", `${Updates.partsFirst}; ${admin} package-install fwupd`, "", false);
    }

    function run(kind, line, done, restart) {
        if (busy) return;
        busy = kind;
        message = "";
        runner.done = done;
        runner.restart = restart;
        runner.command = ["sh", "-c", line];
        runner.running = true;
    }

    Process {
        id: runner
        property string done
        property bool restart
        stderr: StdioCollector { id: runnerError }
        onExited: code => {
            root.busy = "";
            // 126 and 127: the password was cancelled.
            if (code === 0) {
                root.message = done;
                if (restart) root.restartNeeded = true;
            } else if (code !== 126 && code !== 127) {
                root.message = runnerError.text.trim().split("\n").pop() || "That didn't work. Try again in a little while.";
            }
            root.check();
            Updates.check();
        }
    }

    function restart() {
        Quickshell.execDetached(["systemctl", "reboot"]);
    }
}
