#!/usr/bin/env bash
# Makes install-app.sh the opener for app downloads (.deb, AppImage, Flatpak, Arch packages),
# so the browser's "Open" or a double click in Files installs them; audio files open in the
# shell's music player (../music/open.sh), which is in the launcher as Music too; pictures and videos
# in the shell's Gallery (../gallery/open.sh), in the launcher as Gallery; folders and PDFs open in
# the desktop's own apps; Files gets folder sizes, a Drives place and Delete
# Permanently; and adds Flathub for the app store. The shell runs this at start; it is quick and safe to repeat.
here="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
applications="$HOME/.local/share/applications"
mkdir -p "$applications"

types="application/vnd.debian.binary-package application/x-deb application/x-debian-package \
application/vnd.appimage application/x-appimage application/x-iso9660-appimage \
application/vnd.flatpak.ref application/vnd.flatpak application/x-alpm-package"

cat > "$applications/graphite-install.desktop" <<ENTRY
[Desktop Entry]
Type=Application
Name=Install app
Comment=Installs a downloaded app where it belongs
Icon=system-software-install
Exec=bash "$here/install-app.sh" %f
NoDisplay=true
MimeType=$(tr ' ' ';' <<<"$types" | tr -s ';');
ENTRY

command -v xdg-mime >/dev/null && xdg-mime default graphite-install.desktop $types

audio="audio/mpeg audio/mp3 audio/x-mp3 audio/flac audio/x-flac audio/ogg audio/x-vorbis+ogg audio/vorbis \
audio/opus audio/x-opus+ogg audio/wav audio/x-wav audio/vnd.wave audio/mp4 audio/x-m4a audio/aac audio/x-aac \
audio/x-aiff audio/aiff audio/x-ms-wma audio/x-ape audio/x-wavpack audio/x-matroska audio/webm audio/x-musepack"

# The shell's own windows that are apps of their own (Music, Task Manager, Control Panel): an
# entry and an icon each, so the taskbar and Alt+Tab show them apart (Apps.windowKey). The icons
# go in the icon theme's fallback (hicolor), which every theme looks in.
icons="${XDG_DATA_HOME:-$HOME/.local/share}/icons/hicolor/scalable/apps"
mkdir -p "$icons"
for icon in "$here"/icons/*.svg; do
    ln -sfn "$icon" "$icons/$(basename "$icon")"
done

shell_app() {
    local id="$1" name="$2" comment="$3" target="$4"
    cat > "$applications/$id.desktop" <<SHELLAPP
[Desktop Entry]
Type=Application
Name=$name
Comment=$comment
Icon=$id
Exec=qs -c graphite ipc call $target open
NoDisplay=true
SHELLAPP
}
shell_app graphite-taskmanager "Task Manager" "What is running, and what each is using" taskmanager
shell_app graphite-controlpanel "Control Panel" "Settings for the desktop" settings

cat > "$applications/graphite-music.desktop" <<ENTRY
[Desktop Entry]
Type=Application
Name=Music
Comment=Play music, favourites and playlists
Icon=graphite-music
Exec=bash "$here/../music/open.sh" %f
Categories=AudioVideo;Audio;Player;
MimeType=$(tr ' ' ';' <<<"$audio" | tr -s ';');
ENTRY

command -v xdg-mime >/dev/null && xdg-mime default graphite-music.desktop $audio

pictures="image/png image/jpeg image/pjpeg image/gif image/webp image/bmp image/x-bmp image/svg+xml image/tiff \
image/avif image/heic image/heif image/jxl image/x-icon image/vnd.microsoft.icon image/x-tga"
videos="video/mp4 video/x-m4v video/x-matroska video/webm video/quicktime video/x-msvideo video/x-ms-wmv \
video/x-flv video/mpeg video/mp2t video/3gpp video/ogg"

cat > "$applications/graphite-gallery.desktop" <<ENTRY
[Desktop Entry]
Type=Application
Name=Gallery
Comment=Look through photos and play videos
Icon=graphite-gallery
Exec=bash "$here/../gallery/open.sh" %f
Categories=Graphics;Viewer;AudioVideo;Video;Player;
MimeType=$(tr ' ' ';' <<<"$pictures $videos" | tr -s ';');
ENTRY

command -v xdg-mime >/dev/null && xdg-mime default graphite-gallery.desktop $pictures $videos

# Folders and documents open in the desktop's own apps rather than in the
# terminal (Kitty's "kitty-open" claims folders, pictures and text); a choice of the person's own stays.
prefer() {
    local app="$1" type current
    shift
    [ -f "/usr/share/applications/$app" ] || [ -f "$applications/$app" ] || return 0
    for type in "$@"; do
        current="$(xdg-mime query default "$type" 2>/dev/null)"
        if [ -z "$current" ] || [ "$current" = kitty-open.desktop ]; then
            xdg-mime default "$app" "$type"
        fi
    done
}
if command -v xdg-mime >/dev/null; then
    prefer org.gnome.Nautilus.desktop inode/directory
    prefer org.gnome.Papers.desktop application/pdf
fi
command -v update-desktop-database >/dev/null && update-desktop-database "$applications" 2>/dev/null

# Files: "Delete Permanently" in its menus, and a Size column that gives folders their size too
# (../files/folder-sizes.py, with Arch's nautilus-python), in place of its own Size column when
# its columns are still as they came.
extensions="${XDG_DATA_HOME:-$HOME/.local/share}/nautilus-python/extensions"
mkdir -p "$extensions"
ln -sfn "$here/../files/folder-sizes.py" "$extensions/graphite-folder-sizes.py"
# "Convert to" in its right-click menu: songs, videos and pictures to another format
# (../files/convert.py, which runs ../files/convert-files.py with ffmpeg).
ln -sfn "$here/../files/convert.py" "$extensions/graphite-convert.py"
# The New Tab button (../files/new-tab.py) is turned off: its link is taken away should an
# older setup have made it. Link it as the others to turn it back on.
rm -f "$extensions/graphite-new-tab.py"
# "Add to favourites" in its right-click menu, for the launcher's Favourites (../files/favourites.py).
ln -sfn "$here/../files/favourites.py" "$extensions/graphite-favourites.py"
# Its menus stay open whichever app started it (../files/nautilus).
mkdir -p "$HOME/.local/bin"
ln -sfn "$here/../files/nautilus" "$HOME/.local/bin/nautilus"
# And the Drives place in its sidebar, with the space left on each drive.
bash "$here/../files/drives.sh"
if command -v gsettings >/dev/null; then
    gsettings set org.gnome.nautilus.preferences show-delete-permanently true
    if [ -f /usr/lib/nautilus/extensions-4/libnautilus-python.so ] &&
        [ "$(gsettings get org.gnome.nautilus.list-view default-visible-columns)" = "['name', 'size', 'date_modified']" ]; then
        gsettings set org.gnome.nautilus.list-view default-visible-columns "['name', 'graphite_size', 'date_modified']"
    fi
fi
if command -v flatpak >/dev/null; then
    flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo >/dev/null 2>&1
    # Flathub's catalogue, for searching it in the Apps window (in the background: it downloads).
    (flatpak update --user --appstream flathub >/dev/null 2>&1 &)
fi
exit 0
