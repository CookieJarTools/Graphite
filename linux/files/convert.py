# Graphite: "Convert to" in Files' (Nautilus') right-click menu, for songs, videos and pictures,
# one file or many: an M4A that a player won't take becomes an MP3 beside it, tags and cover
# kept. The menu only offers what every file chosen can become (songs other songs; videos other
# videos, a GIF, or their sound alone; pictures other pictures), leaving out the format they're
# all in already. The work is done by convert-files.py, beside this, as a program of its own, so
# Files stays quick and closing it doesn't stop a conversion; it says how it went in a
# notification. apps/register.sh links this into ~/.local/share/nautilus-python/extensions; it
# needs Arch's nautilus-python and ffmpeg.
import os

from gi.repository import GLib, GObject, Nautilus

WORKER = os.path.join(os.path.dirname(os.path.realpath(__file__)), "convert-files.py")

# What each kind of file can become: (format, label), in the order the menu shows them.
TARGETS = {
    "audio": [("mp3", "MP3"), ("m4a", "M4A (AAC)"), ("flac", "FLAC (lossless)"), ("ogg", "OGG Vorbis"), ("opus", "Opus"), ("wav", "WAV")],
    "video": [("mp4", "MP4 (H.264)"), ("mkv", "MKV"), ("webm", "WebM (VP9)"), ("gif", "GIF"), ("mp3", "MP3 (sound only)"), ("m4a", "M4A (sound only)")],
    "image": [("png", "PNG"), ("jpg", "JPG"), ("webp", "WebP")],
}
# Extensions that are already a format above, to leave it out of the menu.
SAME = {"jpeg": "jpg", "oga": "ogg", "aac": "m4a"}
# Pictures ffmpeg and Pillow can't draw.
NOT_PICTURES = {"image/svg+xml", "image/x-xcf", "image/vnd.djvu"}


def kind_of(file):
    if file.get_uri_scheme() != "file" or file.is_directory():
        return None
    mime = file.get_mime_type() or ""
    if mime.startswith("audio/"):
        return "audio"
    if mime.startswith("video/"):
        return "video"
    if mime.startswith("image/") and mime not in NOT_PICTURES:
        return "image"
    return None


def extension_of(file):
    ext = os.path.splitext(file.get_name())[1].lower().lstrip(".")
    return SAME.get(ext, ext)


class ConvertTo(GObject.GObject, Nautilus.MenuProvider):
    def get_file_items(self, files):
        if not files:
            return []
        kinds = {kind_of(file) for file in files}
        if len(kinds) != 1 or None in kinds:
            return []
        kind = kinds.pop()
        extensions = {extension_of(file) for file in files}
        paths = [file.get_location().get_path() for file in files]

        top = Nautilus.MenuItem(name="GraphiteConvert::Top", label="Convert to")
        submenu = Nautilus.Menu()
        top.set_submenu(submenu)
        for fmt, label in TARGETS[kind]:
            if extensions == {fmt}:
                continue
            item = Nautilus.MenuItem(name=f"GraphiteConvert::{fmt}", label=label)
            item.connect("activate", self.convert, fmt, paths)
            submenu.append_item(item)
        return [top]

    def convert(self, _item, fmt, paths):
        # GLib reaps it when it ends.
        GLib.spawn_async(["python3", WORKER, fmt, *paths], flags=GLib.SpawnFlags.SEARCH_PATH)
