#!/usr/bin/env python3
# What the shell's Gallery (quickshell/services/Gallery.qml) knows about pictures and videos,
# worked out with ffprobe and ffmpeg and kept in ~/.cache/graphite/gallery by each file's path,
# size and time changed, so a folder opens at once the second time. Each command prints JSON:
#
#   gallery.py folder PATH          the pictures and videos beside PATH (or in it, for a
#                                   folder), in the order Files lists them:
#                                   { "paths": [...], "items": [{ path, kind, size, modified }] }
#   gallery.py describe PATH...     [{ path, kind, size, modified, width, height, duration,
#                                   thumb, preview }]
#
# Qt shows most pictures itself, thumbnails included, so those only get their size and date.
# Videos get a thumbnail (a frame a little way in), their length and size in pixels. Pictures
# Qt can't read (HEIC, AVIF, JPEG XL) get a `preview`, a JPEG made with ImageMagick or ffmpeg,
# and a thumbnail from it.
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

PICTURE_EXTENSIONS = {
    ".jpg", ".jpeg", ".jpe", ".jfif", ".png", ".gif", ".webp", ".bmp", ".svg", ".tif", ".tiff",
    ".ico", ".tga"
}
CONVERTED_EXTENSIONS = {".heic", ".heif", ".avif", ".jxl"}
VIDEO_EXTENSIONS = {
    ".mp4", ".m4v", ".mkv", ".webm", ".mov", ".avi", ".wmv", ".flv", ".mpg", ".mpeg", ".ts",
    ".m2ts", ".mts", ".3gp", ".ogv"
}
THUMB_SIZE = 320
PREVIEW_SIZE = 2560

cache_root = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "graphite", "gallery")


def cache_key(path):
    status = os.stat(path)
    return hashlib.sha1(f"{path}\0{status.st_size}\0{status.st_mtime_ns}".encode()).hexdigest()


def cache_file(kind, key, extension):
    folder = os.path.join(cache_root, kind)
    os.makedirs(folder, exist_ok=True)
    return os.path.join(folder, key + extension)


def natural_order(path):
    name = os.path.basename(path).lower()
    return [int(part) if part.isdigit() else part for part in re.split(r"(\d+)", name)]


def kind_of(path):
    extension = os.path.splitext(path)[1].lower()
    if extension in VIDEO_EXTENSIONS:
        return "video"
    if extension in CONVERTED_EXTENSIONS:
        return "converted"
    if extension in PICTURE_EXTENSIONS:
        return "picture"
    return ""


def basics(path):
    status = os.stat(path)
    return {"path": path, "kind": kind_of(path), "size": status.st_size, "modified": int(status.st_mtime)}


def probe(path):
    result = subprocess.run(
        ["ffprobe", "-v", "quiet", "-print_format", "json", "-show_format", "-show_streams", path],
        capture_output=True, text=True)
    try:
        return json.loads(result.stdout or "{}")
    except json.JSONDecodeError:
        return {}


def made(target):
    return target if os.path.exists(target) and os.path.getsize(target) > 0 else ""


def video_thumb(path, key, duration):
    target = cache_file("thumbs", key, ".jpg")
    if made(target):
        return target
    # A little way in: the first frame is often black, or a title card.
    at = min(2.0, duration * 0.1) if duration > 0 else 0
    subprocess.run(
        ["ffmpeg", "-v", "quiet", "-y", "-ss", f"{at:.2f}", "-i", path, "-an", "-frames:v", "1",
         "-vf", f"scale={THUMB_SIZE}:{THUMB_SIZE}:force_original_aspect_ratio=increase", target],
        capture_output=True)
    return made(target)


def convert_picture(path, target, size):
    # ImageMagick reads HEIC through libheif and turns the picture upright by its EXIF; ffmpeg
    # is the fallback, as it is always there.
    magick = shutil.which("magick")
    if magick:
        subprocess.run(
            [magick, path + "[0]", "-auto-orient", "-resize", f"{size}x{size}>", "-quality", "90", target],
            capture_output=True)
        if made(target):
            return target
    subprocess.run(
        ["ffmpeg", "-v", "quiet", "-y", "-i", path, "-frames:v", "1",
         "-vf", f"scale='min({size},iw)':'min({size},ih)':force_original_aspect_ratio=decrease", target],
        capture_output=True)
    return made(target)


def describe(path):
    try:
        key = cache_key(path)
        item = basics(path)
    except OSError:
        return None
    saved = cache_file("info", key, ".json")
    try:
        with open(saved) as file:
            return json.load(file)
    except (OSError, json.JSONDecodeError):
        pass

    item.update({"width": 0, "height": 0, "duration": 0, "thumb": "", "preview": ""})
    if item["kind"] in ("video", "converted"):
        found = probe(path)
        video = next((stream for stream in found.get("streams", []) if stream.get("codec_type") == "video"), {})
        width, height = int(video.get("width") or 0), int(video.get("height") or 0)
        # A phone video filmed upright says so with a rotation rather than its size.
        rotation = 0
        for side in video.get("side_data_list") or []:
            rotation = int(float(side.get("rotation") or 0)) or rotation
        if abs(rotation) % 180 == 90:
            width, height = height, width
        item["width"], item["height"] = width, height
        item["duration"] = float(found.get("format", {}).get("duration") or 0)
    if item["kind"] == "video":
        item["thumb"] = video_thumb(path, key, item["duration"])
    elif item["kind"] == "converted":
        item["preview"] = convert_picture(path, cache_file("previews", key, ".jpg"), PREVIEW_SIZE)
        item["thumb"] = convert_picture(item["preview"] or path, cache_file("thumbs", key, ".jpg"), THUMB_SIZE)

    with open(saved, "w") as file:
        json.dump(item, file)
    return item


def describe_all(paths):
    with ThreadPoolExecutor(max_workers=6) as pool:
        return [item for item in pool.map(describe, paths) if item]


def folder_listing(path):
    folder = path if os.path.isdir(path) else os.path.dirname(path)
    try:
        names = os.listdir(folder)
    except OSError:
        names = []
    paths = sorted((os.path.join(folder, name) for name in names if not name.startswith(".")), key=natural_order)
    paths = [candidate for candidate in paths if kind_of(candidate) and os.path.isfile(candidate)]
    # A file of a kind the list doesn't know still shows, at the top.
    if os.path.isfile(path) and path not in paths:
        paths.insert(0, path)
    items = []
    for candidate in paths:
        try:
            items.append(basics(candidate))
        except OSError:
            pass
    return {"paths": [item["path"] for item in items], "items": items}


def main():
    if len(sys.argv) < 3:
        print("usage: gallery.py folder PATH | describe PATH...", file=sys.stderr)
        return 2
    command, arguments = sys.argv[1], sys.argv[2:]
    if command == "folder":
        print(json.dumps(folder_listing(os.path.abspath(arguments[0]))))
    elif command == "describe":
        print(json.dumps(describe_all([os.path.abspath(path) for path in arguments if os.path.isfile(path)])))
    else:
        print("unknown command: " + command, file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())
