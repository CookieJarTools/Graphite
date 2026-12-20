#!/usr/bin/env bash
# Sets up Graphite on an existing Arch Linux install (a VirtualBox or VMware VM, or a real
# machine): installs Hyprland, Quickshell and what the shell uses, starts the services, and
# links the configs to this checkout, so the shell runs straight from the repo. Run it as your
# normal user (it asks for sudo), from the checkout, for example in a VM's shared folder:
#
#   bash /mnt/StartMenu/linux/setup.sh         (VirtualBox)
#   bash /mnt/hgfs/StartMenu/linux/setup.sh    (VMware)
#
# linux/vm/make-vm.ps1 does all of this, and the Arch install, by itself.
# Safe to run again: packages already there are skipped, existing configs are moved aside
# to *.bak once.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

packages=(
    # The desktop
    hyprland quickshell qt6-wayland qt6-svg qt6-imageformats qt6-multimedia qt6-multimedia-ffmpeg ffmpeg xdg-desktop-portal-hyprland hyprpolkitagent hyprlock
    # Look
    papirus-icon-theme adwaita-icon-theme capitaine-cursors inter-font ttf-jetbrains-mono dconf
    # Apps' saved sign-ins (system/session.sh)
    gnome-keyring
    # Sound, network, Bluetooth (the quick settings panel)
    pipewire wireplumber pipewire-pulse networkmanager network-manager-applet bluez bluez-utils
    # The Control Panel's helpers: idle, night light, brightness, update checks, firewall, printers
    hypridle hyprsunset brightnessctl pacman-contrib ufw cups cups-pk-helper system-config-printer avahi nss-mdns
    # Apps to test with
    kitty nautilus firefox libnotify loupe celluloid papers slurp wl-clipboard xdg-user-dirs udisks2 gvfs exfatprogs ntfs-3g dosfstools
    # Installing apps by opening the download (apps/install-app.sh): Ubuntu apps in a
    # container, AppImages, Flatpak and the app store
    distrobox podman flatpak fuse2 gnome-software xdg-utils desktop-file-utils
    # System sounds (quickshell/services/Sounds.qml), Windows dynamic disks and partitions (Drives)
    ocean-sound-theme libldm gptfdisk ntfsprogs nautilus-python python-pillow arch-audit
    # Wallpapers: the file picker, and live (video) wallpapers (quickshell/services/Wallpaper.qml).
    # Wallpaper Engine scenes also need linux-wallpaperengine-git from the AUR.
    zenity qt6-multimedia qt6-multimedia-ffmpeg
    # Building the title bars for the Hyprland installed (hypr/titlebars/build.sh)
    gcc make pkgconf
)
services=(NetworkManager.service bluetooth.service cups.socket avahi-daemon.service)

# The VM software's guest tools: shared folders, clipboard, resizing with the window.
case "$(systemd-detect-virt || true)" in
    oracle)
        packages+=(virtualbox-guest-utils)
        services+=(vboxservice.service)
        ;;
    vmware)
        packages+=(open-vm-tools gtkmm3)
        services+=(vmtoolsd.service vmware-vmblock-fuse.service)
        ;;
esac

echo "Installing packages..."
sudo pacman -Syu --needed --noconfirm "${packages[@]}"

echo "Starting services..."
sudo systemctl enable --now "${services[@]}"

echo "Putting Graphite's system parts in place (updates without a terminal, the firewall)..."
sudo bash "$here/system/install.sh"

# VMware's shared folders (this checkout among them) mounted at every start, not just today.
if [ "$(systemd-detect-virt || true)" = vmware ] && ! grep -q "vmhgfs-fuse" /etc/fstab; then
    echo "Mounting VMware shared folders at /mnt/hgfs on every start..."
    sudo mkdir -p /mnt/hgfs
    echo ".host:/ /mnt/hgfs fuse.vmhgfs-fuse defaults,allow_other,nofail 0 0" | sudo tee -a /etc/fstab >/dev/null
fi
# VirtualBox's shared folders belong to the vboxsf group.
if getent group vboxsf >/dev/null && ! id -nG | grep -qw vboxsf; then
    sudo usermod -aG vboxsf "$USER"
    echo "Added you to vboxsf (for the shared folder); takes effect at your next sign-in."
fi

link() {
    local target="$1" link="$2"
    mkdir -p "$(dirname "$link")"
    if [ -e "$link" ] && [ ! -L "$link" ]; then
        echo "Keeping your $link as $link.bak"
        mv "$link" "$link.bak"
    fi
    ln -sfn "$target" "$link"
    echo "Linked $link -> $target"
}

link "$here/quickshell" "$HOME/.config/quickshell/graphite"
link "$here/hypr/hyprland.lua" "$HOME/.config/hypr/hyprland.lua"

cat <<'DONE'

Done. Log in on the console and start the desktop with:

    start-hyprland

Super opens the launcher, Alt+Tab switches windows, Super+Enter opens a terminal.
Try a notification with:  notify-send "Hello" "From Graphite"
DONE
