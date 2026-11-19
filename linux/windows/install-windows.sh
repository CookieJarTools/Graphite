#!/usr/bin/env bash
# Install Windows alongside Graphite, for games whose anti-cheat won't run on Linux. In a
# terminal (the launcher's "Install Windows" runs it): the newest Windows 11 ISO from
# Microsoft's own page (opened in the browser, where the person downloads it: Microsoft's
# links come from that page, for a day), a USB stick made Windows Setup from it (graphite-admin
# windows-usb, with Graphite's answers: only the drive and an account are asked), and the
# computer restarted into it. Setup puts a Return to Linux button on Windows' desktop.
# Once Windows is in, it offers a restart into Windows instead (graphite-admin windows-restart).
set -euo pipefail

here="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
linux="$(dirname "$here")"
admin=/usr/local/lib/graphite/graphite-admin
page="https://www.microsoft.com/en-gb/software-download/windows11"
say() { printf '\n\033[1m%s\033[0m\n' "$*"; }
ask() { local answer; read -r -p "$1 [Y/n] " answer; [[ ! "$answer" =~ ^[Nn] ]]; }
stop() { printf '\n%s\n' "$*"; read -r -p "Press Enter to close." _; exit 1; }

if efibootmgr 2>/dev/null | grep -q ' Windows Boot Manager'; then
    say "Windows is already installed on this computer."
    if ask "Restart into Windows now?"; then
        pkexec "$admin" windows-restart && systemctl reboot
    fi
    exit 0
fi

say "Install Windows alongside Graphite"
cat <<'TEXT'
This makes a USB stick that installs Windows 11 Home, then restarts into it.
  - Everything on the USB stick is erased. It needs 8 GB or more.
  - Windows Setup shows your drives and you choose the one for Windows.
    That drive is erased, so pick the empty one meant for Windows.
  - Then you choose a name and password for your Windows account. Nothing else is asked.
  - Windows' desktop gets a "Return to Linux" button.
If Windows was activated on this PC before, it activates again by itself once online.
TEXT

# Graphite's system parts put in place first, when this copy has moved on (as Updates.qml's
# partsFirst does).
parts="$(cd -P "$linux/system" && cat graphite-admin system-update aur-update pin-check boot-setup.sh *.service *.timer *.policy *.rules *.conf ../windows/autounattend.xml ../windows/oem/Graphite/*.ps1 2>/dev/null | sha256sum | cut -d' ' -f1)"
if [ "$parts" != "$(cat /var/lib/graphite/system-parts 2>/dev/null)" ]; then
    say "Updating Graphite's system parts first (your password)..."
    pkexec "$admin" install >/dev/null || stop "Graphite's system parts couldn't be updated."
fi

# ---------- the ISO ----------

downloads="$(xdg-user-dir DOWNLOAD 2>/dev/null || echo "$HOME/Downloads")"
newest_iso() {
    find "$downloads" -maxdepth 1 -type f -iname 'Win*11*.iso' -mmin -1440 -printf '%T@ %p\n' 2>/dev/null |
        sort -rn | head -1 | cut -d' ' -f2-
}
iso="$(newest_iso)"
if [ -n "$iso" ] && ask "Use $(basename "$iso"), downloaded today?"; then
    :
else
    started="$(date +%s)"
    say "Opening Microsoft's download page..."
    cat <<'TEXT'
On the page, under "Download Windows 11 Disk Image (ISO) for x64 devices":
  1. Choose "Windows 11 (multi-edition ISO for x64 devices)" and press Download Now.
  2. Choose "English (United States)" and press Confirm.
  3. Press "64-bit Download". It's about 7.5 GB; this carries on by itself when it's done.
TEXT
    xdg-open "$page" >/dev/null 2>&1 &
    printf '\nWaiting for the download in %s' "$downloads"
    iso=""
    while :; do
        found="$(newest_iso)"
        if [ -n "$found" ] && [ "$(stat -c %Y "$found")" -ge "$started" ] &&
            ! ls "$downloads"/*.part "$downloads"/*.crdownload >/dev/null 2>&1; then
            # Finished: its size has stopped changing.
            size="$(stat -c %s "$found")"; sleep 5
            if [ "$size" = "$(stat -c %s "$found")" ]; then iso="$found"; break; fi
        fi
        printf '.'; sleep 5
    done
    echo
fi
say "Using $(basename "$iso") ($(du -h "$iso" | cut -f1))"

# ---------- the USB stick ----------

mapfile -t sticks < <(lsblk -dbnpo NAME,TRAN,TYPE,SIZE | awk '$2=="usb" && $3=="disk" && $4>=7000000000 {print $1}')
while [ ${#sticks[@]} -eq 0 ]; do
    read -r -p $'\nPlug in a USB stick of 8 GB or more, then press Enter. ' _
    mapfile -t sticks < <(lsblk -dbnpo NAME,TRAN,TYPE,SIZE | awk '$2=="usb" && $3=="disk" && $4>=7000000000 {print $1}')
done
say "USB drives:"
for i in "${!sticks[@]}"; do
    printf '  %d. %s  %s  %s\n' $((i + 1)) "$(lsblk -dno SIZE "${sticks[$i]}" | xargs)" \
        "$(lsblk -dno VENDOR,MODEL "${sticks[$i]}" | xargs)" "$(lsblk -no LABEL "${sticks[$i]}" | xargs)"
done
choice=1
if [ ${#sticks[@]} -gt 1 ]; then
    read -r -p "Which one? " choice
    [[ "$choice" =~ ^[0-9]+$ ]] && [ "$choice" -ge 1 ] && [ "$choice" -le ${#sticks[@]} ] || stop "No such drive."
fi
stick="${sticks[$((choice - 1))]}"
name="$(lsblk -dno SIZE "$stick" | xargs) $(lsblk -dno VENDOR,MODEL "$stick" | xargs)"
read -r -p $'\n'"Everything on the $name USB drive will be erased. Type ERASE to carry on: " answer
[ "$answer" = ERASE ] || stop "Nothing was changed."

say "Making the USB stick (your password). This takes 10 to 20 minutes..."
pkexec "$admin" windows-usb "$stick" "$iso" || stop "The USB stick wasn't finished."

say "The USB stick is ready, and the computer starts Windows Setup next time."
echo "Leave the USB stick in until Windows has finished installing."
if ask "Restart now?"; then
    systemctl reboot
fi
