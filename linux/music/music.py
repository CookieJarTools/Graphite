#!/usr/bin/env python3
# What the shell's music player (quickshell/services/Music.qml) knows about audio files, worked
# out with ffprobe and ffmpeg and kept in ~/.cache/graphite/music by each file's path, size and
# time changed, so a folder opens at once the second time. Each command prints JSON:
#
#   music.py folder PATH          the audio files beside PATH (or in it, for a folder), in the
#                                 order Files lists them: { "paths": [...], "tracks": [...] }
#   music.py describe PATH...     [{ path, title, artist, album, duration, art }]
#   music.py peaks PATH           the waveform: 120 heights from 0 to 1
#
# `art` is a picture file: the one inside the audio file, else the folder's cover.jpg and the
# like, else "".
import hashlib
import json
import os
import re
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

AUDIO_EXTENSIONS = {
    ".mp3", ".flac", ".ogg", ".oga", ".opus", ".wav", ".m4a", ".aac", ".wma", ".aif", ".aiff",
    ".ape", ".wv", ".mka", ".webm", ".alac", ".mp2", ".mpc"
}
COVER_NAMES = ["cover", "folder", "front", "album", "albumart"]
COVER_EXTENSIONS = [".jpg", ".jpeg", ".png", ".webp"]
PEAK_COUNT = 120

cache_root = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "graphite", "music")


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


def is_audio(path):
    return os.path.isfile(path) and os.path.splitext(path)[1].lower() in AUDIO_EXTENSIONS


def folder_cover(folder):
    try:
        names = {name.lower(): name for name in os.listdir(folder)}
    except OSError:
        return ""
    for stem in COVER_NAMES:
        for extension in COVER_EXTENSIONS:
            found = names.get(stem + extension)
            if found:
                return os.path.join(folder, found)
    return ""


def probe(path):
    result = subprocess.run(
        ["ffprobe", "-v", "quiet", "-print_format", "json", "-show_format", "-show_streams", path],
        capture_output=True, text=True)
    try:
        return json.loads(result.stdout or "{}")
    except json.JSONDecodeError:
        return {}


def extract_cover(path, key):
    target = cache_file("art", key, ".jpg")
    if os.path.exists(target):
        return target
    # Covers can be several megapixels: scaled down to what the player shows (twice over, for
    # sharp edges on scaled screens).
    subprocess.run(
        ["ffmpeg", "-v", "quiet", "-y", "-i", path, "-an", "-map", "0:v:0", "-frames:v", "1",
         "-vf", "scale=480:480:force_original_aspect_ratio=increase", target],
        capture_output=True)
    return target if os.path.exists(target) and os.path.getsize(target) > 0 else ""


def describe(path):
    try:
        key = cache_key(path)
    except OSError:
        return None
    saved = cache_file("tags", key, ".json")
    try:
        with open(saved) as file:
            return json.load(file)
    except (OSError, json.JSONDecodeError):
        pass

    found = probe(path)
    streams = found.get("streams", [])
    # Ogg and Opus keep their tags on the stream rather than the file.
    tags = {}
    for source in [found.get("format", {})] + streams:
        for name, value in (source.get("tags") or {}).items():
            tags.setdefault(name.lower(), value)
    has_cover = any(stream.get("codec_type") == "video" for stream in streams)
    art = extract_cover(path, key) if has_cover else ""

    track = {
        "path": path,
        "title": (tags.get("title") or os.path.splitext(os.path.basename(path))[0]).strip(),
        "artist": (tags.get("artist") or tags.get("album_artist") or "").strip(),
        "album": (tags.get("album") or "").strip(),
        "duration": float(found.get("format", {}).get("duration") or 0),
        "art": art or folder_cover(os.path.dirname(path))
    }
    with open(saved, "w") as file:
        json.dump(track, file)
    return track


def describe_all(paths):
    with ThreadPoolExecutor(max_workers=8) as pool:
        return [track for track in pool.map(describe, paths) if track]


def folder_listing(path):
    folder = path if os.path.isdir(path) else os.path.dirname(path)
    try:
        names = os.listdir(folder)
    except OSError:
        names = []
    paths = sorted((os.path.join(folder, name) for name in names if not name.startswith(".")), key=natural_order)
    paths = [candidate for candidate in paths if is_audio(candidate)]
    # A file of a kind the list doesn't know still plays, at the top.
    if os.path.isfile(path) and path not in paths:
        paths.insert(0, path)
    return {"paths": paths, "tracks": describe_all(paths)}


def peaks(path):
    key = cache_key(path)
    saved = cache_file("peaks", key, ".json")
    try:
        with open(saved) as file:
            return json.load(file)
    except (OSError, json.JSONDecodeError):
        pass
    # Mono, 8-bit, 2000 samples a second: plenty for 120 bars, and fast even for long files.
    samples = subprocess.run(
        ["ffmpeg", "-v", "quiet", "-i", path, "-vn", "-ac", "1", "-ar", "2000", "-f", "u8", "-"],
        capture_output=True).stdout
    if not samples:
        return []
    size = max(1, len(samples) // PEAK_COUNT)
    heights = []
    for index in range(PEAK_COUNT):
        chunk = samples[index * size:(index + 1) * size]
        if not chunk:
            heights.append(0)
            continue
        # The chunk's loudness (root mean square) rather than its single loudest sample, which
        # would make every bar of a mastered song the same height.
        heights.append((sum((sample - 128) ** 2 for sample in chunk) / len(chunk)) ** 0.5)
    loudest = max(heights) or 1
    heights = [round(min(1, height / loudest), 3) for height in heights]
    with open(saved, "w") as file:
        json.dump(heights, file)
    return heights


def main():
    if len(sys.argv) < 3:
        print("usage: music.py folder PATH | describe PATH... | peaks PATH", file=sys.stderr)
        return 2
    command, arguments = sys.argv[1], sys.argv[2:]
    if command == "folder":
        print(json.dumps(folder_listing(os.path.abspath(arguments[0]))))
    elif command == "describe":
        print(json.dumps(describe_all([os.path.abspath(path) for path in arguments if os.path.isfile(path)])))
    elif command == "peaks":
        print(json.dumps(peaks(os.path.abspath(arguments[0]))))
    else:
        print("unknown command: " + command, file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())
