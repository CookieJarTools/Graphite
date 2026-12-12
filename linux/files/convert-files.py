#!/usr/bin/env python3
# Graphite: converts songs, videos and pictures to another format, each written beside the one it
# came from, which stays as it was ("Song.m4a" gives "Song.mp3"; "Song (2).mp3" if that's taken).
# Files' "Convert to" menu (convert.py) starts it:  convert-files.py <format> <file>...
# Songs keep their tags and cover art (WAV holds no cover). Pictures go through Pillow, keeping
# their camera details; the rest through ffmpeg. A notification says it has started and, once
# done, how it went; a click on it opens the folder.
import base64
import concurrent.futures
import json
import os
import struct
import subprocess
import sys
import tempfile
import threading

FORMATS = {
    # format: (kind, ffmpeg's name for the container, how it's encoded, keeps a cover)
    "mp3": ("audio", "mp3", ["-c:a", "libmp3lame", "-q:a", "0", "-id3v2_version", "3"], True),
    "m4a": ("audio", "ipod", ["-c:a", "aac", "-b:a", "256k", "-movflags", "+faststart"], True),
    "flac": ("audio", "flac", ["-c:a", "flac", "-compression_level", "8"], True),
    "ogg": ("audio", "ogg", ["-c:a", "libvorbis", "-q:a", "6"], True),
    "opus": ("audio", "opus", ["-c:a", "libopus", "-b:a", "160k"], True),
    "wav": ("audio", "wav", None, False),
    "mp4": ("video", "mp4", ["-map", "0:v:0", "-map", "0:a:0?", "-c:v", "libx264", "-crf", "20", "-preset", "medium",
                             "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "192k", "-movflags", "+faststart"], False),
    "mkv": ("video", "matroska", ["-map", "0", "-c", "copy"], False),
    "webm": ("video", "webm", ["-map", "0:v:0", "-map", "0:a:0?", "-c:v", "libvpx-vp9", "-crf", "32", "-b:v", "0",
                               "-row-mt", "1", "-c:a", "libopus", "-b:a", "128k"], False),
    "gif": ("video", "gif", ["-map", "0:v:0", "-an", "-vf", "fps=15,scale='min(720,iw)':-2:flags=lanczos,"
                             "split[a][b];[a]palettegen[p];[b][p]paletteuse", "-loop", "0"], False),
    "png": ("image", "PNG", None, False),
    "jpg": ("image", "JPEG", None, False),
    "webp": ("image", "WEBP", None, False),
}
NAMES = {"mp3": "MP3", "m4a": "M4A", "flac": "FLAC", "ogg": "OGG", "opus": "Opus", "wav": "WAV", "mp4": "MP4",
         "mkv": "MKV", "webm": "WebM", "gif": "GIF", "png": "PNG", "jpg": "JPG", "webp": "WebP"}

taken = set()
taken_lock = threading.Lock()


def notify(title, body, replaces=None, icon="emblem-synchronizing", folder=None, sound=None):
    args = ["notify-send", "-a", "Graphite", "-i", icon, "-p"]
    if replaces:
        args += ["-r", replaces]
    if folder:
        args += ["-h", f"string:x-graphite-open:{folder}"]
    if sound:
        args += ["-h", f"string:sound-name:{sound}"]
    try:
        return subprocess.run(args + [title, body], capture_output=True, text=True, timeout=10).stdout.strip() or None
    except (OSError, subprocess.SubprocessError):
        return None


# "Song.mp3" beside "Song.m4a", or "Song (2).mp3" if that's there already (or about to be).
def output_for(path, fmt):
    folder, name = os.path.split(path)
    stem = os.path.splitext(name)[0]
    with taken_lock:
        number = 1
        while True:
            candidate = os.path.join(folder, f"{stem}.{fmt}" if number == 1 else f"{stem} ({number}).{fmt}")
            if candidate not in taken and not os.path.lexists(candidate):
                taken.add(candidate)
                return candidate
            number += 1


def streams_of(path):
    try:
        found = subprocess.run(["ffprobe", "-v", "error", "-show_streams", "-of", "json", path],
                               capture_output=True, text=True, timeout=60)
        return json.loads(found.stdout or "{}").get("streams", [])
    except (OSError, subprocess.SubprocessError, ValueError):
        return []


def ffmpeg(path, target, container, encoding):
    return ffmpeg_inputs([path], target, container, encoding)


def ffmpeg_inputs(paths, target, container, encoding):
    inputs = [arg for path in paths for arg in ("-i", path)]
    part = os.path.join(os.path.dirname(target), f".{os.path.basename(target)}.part")
    try:
        done = subprocess.run(["ffmpeg", "-hide_banner", "-nostdin", "-v", "error", "-y", *inputs,
                               *encoding, "-f", container, part], capture_output=True, text=True)
        if done.returncode == 0 and os.path.getsize(part) > 0:
            os.replace(part, target)
            return None
        return (done.stderr.strip().splitlines() or ["ffmpeg failed"])[-1]
    except OSError as error:
        return str(error)
    finally:
        if os.path.exists(part):
            os.remove(part)


def convert_audio(path, target, fmt):
    _, container, encoding, keeps_cover = FORMATS[fmt]
    streams = streams_of(path)
    sound = next((s for s in streams if s.get("codec_type") == "audio"), None)
    if sound is None:
        return "it has no sound in it"
    if fmt == "wav":
        deep = int(sound.get("bits_per_raw_sample") or 0) > 16  # a hi-res FLAC; lossy sound needs no more than 16
        encoding = ["-c:a", "pcm_s24le" if deep else "pcm_s16le"]
    plain = ["-map", "0:a:0", "-map_metadata", "0", *encoding]
    # The cover: a picture kept in the file (a song's, not a video's own picture).
    cover = next((s for s in streams if s.get("codec_type") == "video"
                  and s.get("disposition", {}).get("attached_pic") == 1
                  and s.get("codec_name") in ("mjpeg", "png")), None)
    if keeps_cover and cover is not None and fmt in ("ogg", "opus"):
        if ogg_with_cover(path, target, container, plain, cover) is None:
            return None
    elif keeps_cover and cover is not None:
        with_cover = ["-map", "0:a:0", "-map", f"0:{cover['index']}", "-map_metadata", "0", *encoding,
                      "-c:v", "copy", "-disposition:v", "attached_pic"]
        if ffmpeg(path, target, container, with_cover) is None:
            return None
    # No cover, or this format wouldn't take it: the sound and tags alone.
    return ffmpeg(path, target, container, plain + ["-vn"])


# OGG and Opus keep a cover as a tag (a FLAC picture block, as text), which ffmpeg won't make
# from a picture itself: it's made here and handed over in a metadata file, as it's too long for
# a command line.
def ogg_with_cover(path, target, container, plain, cover):
    try:
        picture = subprocess.run(["ffmpeg", "-v", "error", "-nostdin", "-i", path, "-map", f"0:{cover['index']}",
                                  "-c", "copy", "-f", "image2pipe", "-"], capture_output=True, timeout=60).stdout
    except (OSError, subprocess.SubprocessError):
        return "couldn't read its cover"
    if not picture:
        return "couldn't read its cover"
    mime = b"image/png" if cover["codec_name"] == "png" else b"image/jpeg"
    block = b"".join([struct.pack(">I", 3), struct.pack(">I", len(mime)), mime, struct.pack(">I", 0),
                      struct.pack(">IIII", int(cover.get("width") or 0), int(cover.get("height") or 0), 24, 0),
                      struct.pack(">I", len(picture)), picture])
    text = base64.b64encode(block).decode().replace("=", "\\=")
    with tempfile.NamedTemporaryFile("w", suffix=".txt", delete=False) as meta:
        meta.write(f";FFMETADATA1\nMETADATA_BLOCK_PICTURE={text}\n")
    try:
        # The song's own tags stay global; the picture is added as the sound's.
        encoding = [*plain[:2], "-map_metadata", "0", "-map_metadata:s:a:0", "1:g", *plain[4:], "-vn"]
        return ffmpeg_inputs([path, meta.name], target, container, encoding)
    finally:
        os.remove(meta.name)


def convert_image(path, target, fmt):
    try:
        from PIL import Image
    except ImportError:
        codec = {"png": ["-c:v", "png"], "jpg": ["-c:v", "mjpeg", "-q:v", "2"], "webp": ["-c:v", "libwebp", "-quality", "90"]}[fmt]
        return ffmpeg(path, target, "image2", ["-frames:v", "1", "-update", "1", *codec])
    part = os.path.join(os.path.dirname(target), f".{os.path.basename(target)}.part")
    try:
        with Image.open(path) as image:
            exif = image.info.get("exif")
            extra = {"exif": exif} if exif else {}
            if fmt == "jpg":
                # JPG has no see-through parts: those go white.
                if image.mode in ("RGBA", "LA", "P"):
                    image = image.convert("RGBA")
                    flat = Image.new("RGB", image.size, "white")
                    flat.paste(image, mask=image.getchannel("A"))
                    image = flat
                elif image.mode != "RGB":
                    image = image.convert("RGB")
                image.save(part, "JPEG", quality=92, **extra)
            elif fmt == "webp":
                image.save(part, "WEBP", quality=90, **extra)
            else:
                image.save(part, "PNG", **extra)
        os.replace(part, target)
        return None
    except Exception as error:  # Pillow raises many kinds; any one means this picture failed.
        return str(error)
    finally:
        if os.path.exists(part):
            os.remove(part)


def convert(path, fmt):
    target = output_for(path, fmt)
    kind, container, encoding, _ = FORMATS[fmt]
    if kind == "image":
        error = convert_image(path, target, fmt)
    elif kind == "audio":
        error = convert_audio(path, target, fmt)
    else:
        error = ffmpeg(path, target, container, encoding)
    with taken_lock:
        taken.discard(target)
    return target, error


def main():
    if len(sys.argv) < 3 or sys.argv[1] not in FORMATS:
        sys.exit(f"usage: {sys.argv[0]} <{'|'.join(FORMATS)}> <file>...")
    fmt, paths = sys.argv[1], [os.path.abspath(p) for p in sys.argv[2:] if os.path.isfile(p)]
    if not paths:
        sys.exit("no files to convert")
    name = NAMES[fmt]
    what = os.path.basename(paths[0]) if len(paths) == 1 else f"{len(paths)} files"
    note = notify(f"Converting to {name}...", f"{what}. It'll be beside the original.")

    # Songs and pictures a few at a time; videos one at a time (ffmpeg uses every core for one).
    workers = 1 if FORMATS[fmt][0] == "video" else max(1, min(4, (os.cpu_count() or 2) // 2))
    with concurrent.futures.ThreadPoolExecutor(workers) as pool:
        results = list(pool.map(lambda p: (p, *convert(p, fmt)), paths))

    failed = [(p, error) for p, _, error in results if error]
    made = [target for _, target, error in results if not error]
    folder = os.path.dirname(made[0] if made else paths[0])
    if not failed:
        body = os.path.basename(made[0]) if len(made) == 1 else f"{len(made)} files converted."
        notify(f"Converted to {name}", body, note, "emblem-ok-symbolic", folder, "complete")
        return
    lines = [f"{os.path.basename(p)}: {error}" for p, error in failed[:3]]
    if len(failed) > 3:
        lines.append(f"and {len(failed) - 3} more")
    title = f"Couldn't convert to {name}" if not made else f"Converted {len(made)} of {len(paths)} to {name}"
    notify(title, "\n".join(lines), note, "dialog-warning", folder)
    sys.exit(1)


if __name__ == "__main__":
    main()
