# Graphite: "Add to favourites" in Files' (Nautilus') right-click menu, on any file or folder (or
# the folder open, from its empty space), for the launcher's Favourites beside its apps. The
# shell keeps them; this asks it through its IPC (launcher favourite/favourites in
# quickshell/modules/Shortcuts.qml). When everything chosen is a favourite already, it offers to
# remove them instead. A favourite folder is also a bookmark in Files' sidebar, since Files' own
# Starred only works inside the home folder, not on other drives. apps/register.sh links this into ~/.local/share/nautilus-python/extensions.
import json
import os
import subprocess

from gi.repository import GLib, GObject, Nautilus

QS = ["qs", "-c", "graphite", "ipc", "call", "launcher"]
BOOKMARKS = os.path.join(os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config"), "gtk-3.0", "bookmarks")


def favourites():
    try:
        out = subprocess.run(QS + ["favourites"], capture_output=True, text=True, timeout=0.5).stdout
        return set(json.loads(out or "[]"))
    except (OSError, subprocess.SubprocessError, ValueError):
        return set()


# Files' sidebar bookmarks: a line each, "file:///path" and an optional name after a space.
def bookmark(paths, on):
    try:
        with open(BOOKMARKS) as handle:
            lines = handle.read().splitlines()
    except OSError:
        lines = []
    uris = [GLib.filename_to_uri(path, None) for path in paths]
    kept = [line for line in lines if line.split(" ", 1)[0] not in uris]
    if on:
        kept += uris
    if kept != lines:
        os.makedirs(os.path.dirname(BOOKMARKS), exist_ok=True)
        with open(BOOKMARKS, "w") as handle:
            handle.write("\n".join(kept) + ("\n" if kept else ""))


def entries(files):
    found = []
    for file in files:
        if file.get_uri_scheme() != "file":
            return []
        path = file.get_location().get_path()
        if path:
            found.append((path, file.is_directory()))
    return found


class Favourites(GObject.GObject, Nautilus.MenuProvider):
    def item(self, chosen, name):
        if not chosen:
            return []
        saved = favourites()
        remove = all(("folder:" if folder else "file:") + path in saved for path, folder in chosen)
        label = "Remove from favourites" if remove else "Add to favourites"
        item = Nautilus.MenuItem(name=name, label=label)
        item.connect("activate", self.set, chosen, not remove)
        return [item]

    def get_file_items(self, files):
        return self.item(entries(files), "GraphiteFavourites::Files")

    def get_background_items(self, folder):
        return self.item(entries([folder]), "GraphiteFavourites::Folder")

    def set(self, _item, chosen, on):
        for path, folder in chosen:
            GLib.spawn_async(QS + ["favourite", path, "true" if folder else "false", "true" if on else "false"],
                             flags=GLib.SpawnFlags.SEARCH_PATH)
        bookmark([path for path, folder in chosen if folder], on)
