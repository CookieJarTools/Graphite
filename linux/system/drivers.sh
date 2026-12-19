#!/usr/bin/env bash
# The Control Panel's Drivers page: what drives each part of the computer, and what could be
# newer. Runs as the person; nothing here changes anything. One line each:
#   DEVICE <graphics|network|sound>|<the device>|<the driver in use, or "">
#   PACKAGE <a driver's package>|<its version>
#   NVIDIA <version now>|<the one before, or ->|<held or ->     (driver-rollback --check)
#   CRASH <time>|<what the kernel said>        the graphics driver's last crash, this start or the one before
#   FWUPD <yes|no>                              whether firmware updates can be looked for
#   FIRMWARE <device>|<version now>|<new version>|<what's new>
here="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"

# ---------- devices ----------

lspci -k 2>/dev/null | awk '
    function flush() { if (kind != "") printf "DEVICE %s|%s|%s\n", kind, name, driver; kind = ""; driver = "" }
    /^[0-9a-f]/ {
        flush()
        line = $0
        sub(/^[^ ]+ /, "", line)
        class = line; sub(/:.*/, "", class)
        name = line; sub(/^[^:]*: /, "", name); sub(/ \(rev [^)]*\)$/, "", name)
        if (class ~ /VGA|3D|Display/) kind = "graphics"
        else if (class ~ /Network|Ethernet/) kind = "network"
        else if (class ~ /Audio/) kind = "sound"
        next
    }
    /Kernel driver in use:/ { driver = $0; sub(/.*: /, "", driver) }
    END { flush() }
'

# ---------- driver packages ----------

# The graphics drivers, the kernel, the processor's microcode and the devices' firmware files.
pacman -Q 2>/dev/null | awk '$1 ~ /^(nvidia(-open)?(-dkms)?|nvidia-utils|lib32-nvidia-utils|nvidia-settings|mesa|lib32-mesa|vulkan-(radeon|intel)|lib32-vulkan-(radeon|intel)|intel-media-driver|libva-nvidia-driver|linux|linux-lts|linux-zen|linux-firmware.*|sof-firmware|intel-ucode|amd-ucode)$/ { printf "PACKAGE %s|%s\n", $1, $2 }'

# ---------- NVIDIA ----------

rollback=/usr/local/lib/graphite/driver-rollback
[ -x "$rollback" ] || rollback="$here/driver-rollback"
read -r now before held < <(bash "$rollback" --check 2>/dev/null)
[ -n "${now:-}" ] && echo "NVIDIA $now|$before|$held"

crash="$( { journalctl -k -b -1 --no-pager -q -o short-unix 2>/dev/null; journalctl -k -b 0 --no-pager -q -o short-unix 2>/dev/null; } \
    | grep -E 'NVRM: Xid|fallen off the bus|amdgpu.*(GPU reset|ring .* timeout)|i915.*GPU HANG' | tail -1)"
if [ -n "$crash" ]; then
    printf 'CRASH %s|%s\n' "${crash%%.*}" "$(cut -d' ' -f3- <<<"$crash" | sed 's/^kernel: //' | cut -c1-160)"
fi

# ---------- firmware ----------

if ! command -v fwupdmgr >/dev/null; then
    echo "FWUPD no"
    exit 0
fi
echo "FWUPD yes"
# The list of updates, fetched again when it's a day old (it says so and stops when it isn't).
timeout 40 fwupdmgr refresh >/dev/null 2>&1 </dev/null || true
timeout 40 fwupdmgr get-updates --json 2>/dev/null </dev/null | python3 -I -c '
import json, sys
try:
    devices = json.load(sys.stdin).get("Devices", [])
except ValueError:
    devices = []
for device in devices:
    releases = device.get("Releases") or []
    if not releases:
        continue
    newest = releases[0]
    summary = " ".join(str(newest.get("Summary", "")).split())
    fields = [device.get("Name", "A device"), device.get("Version", ""), newest.get("Version", ""), summary]
    print("FIRMWARE " + "|".join(field.replace("|", "/") for field in fields))
'
exit 0
