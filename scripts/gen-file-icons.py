#!/usr/bin/env python3
# Writes Graphite's icon theme for files and folders (linux/icons/Graphite), in the Music
# player's look: a file is a soft grey tile with an outline glyph on it, as a song without a
# cover is; a folder is a grey folder, with a glyph on it for the special ones (Music,
# Downloads...). Everything else (apps, symbolic icons) comes from Adwaita, which it inherits.
# linux/gtk/apply.sh links the theme into ~/.local/share/icons and makes it the apps' icon theme.
#
#   python3 scripts/gen-file-icons.py
import os
import shutil

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
TARGET = os.path.join(ROOT, "linux", "icons", "Graphite")

INK = "#e5e5e7"

# Glyphs on a 24 px grid, as the shell's own (assets/icons): outlines, round caps and joins.
GLYPHS = {
    "audio": '<path d="M9 17.5 V6 L19 4 V15.5"/><circle cx="6.5" cy="17.5" r="2.5"/><circle cx="16.5" cy="15.5" r="2.5"/>',
    "video": '<rect x="3.5" y="5.5" width="17" height="13" rx="2.5"/><path d="M10 9.2 V14.8 L14.8 12 Z"/>',
    "image": '<rect x="3.5" y="4.5" width="17" height="15" rx="2.5"/><circle cx="9" cy="9.5" r="1.6"/><path d="M4 17 L9.5 12.5 L13 15.5 L15.5 13.5 L20 17"/>',
    "text": '<path d="M6 6.5 H18 M6 10.5 H18 M6 14.5 H18 M6 18.5 H13"/>',
    "document": '<path d="M7 3.5 H13.5 L18.5 8.5 V19 A1.5 1.5 0 0 1 17 20.5 H7 A1.5 1.5 0 0 1 5.5 19 V5 A1.5 1.5 0 0 1 7 3.5 Z"/><path d="M13.5 3.5 V8.5 H18.5 M8.5 12.5 H15.5 M8.5 16 H15.5"/>',
    "generic": '<path d="M7 3.5 H13.5 L18.5 8.5 V19 A1.5 1.5 0 0 1 17 20.5 H7 A1.5 1.5 0 0 1 5.5 19 V5 A1.5 1.5 0 0 1 7 3.5 Z"/><path d="M13.5 3.5 V8.5 H18.5"/>',
    "archive": '<path d="M4 8 L6 4.5 H18 L20 8 V18.5 A2 2 0 0 1 18 20.5 H6 A2 2 0 0 1 4 18.5 Z"/><path d="M4 8 H20 M10 11.5 H14"/>',
    "code": '<path d="M9 7.5 L4.5 12 L9 16.5 M15 7.5 L19.5 12 L15 16.5 M13 5.5 L11 18.5"/>',
    "sheet": '<rect x="4" y="4.5" width="16" height="15" rx="2.5"/><path d="M4 10 H20 M4 15 H20 M10 4.5 V19.5"/>',
    "slides": '<rect x="3.5" y="4.5" width="17" height="12" rx="2"/><path d="M12 16.5 V20 M9 20 H15 M8 12.5 V10 M12 12.5 V8 M16 12.5 V11"/>',
    "program": '<rect x="3.5" y="4.5" width="17" height="15" rx="2.5"/><path d="M3.5 8.5 H20.5 M7.5 12 L10 14 L7.5 16 M12 16 H16"/>',
    "font": '<path d="M5 19 L10.5 5 H11.5 L17 19 M7.2 14 H14.8"/><path d="M17 12.5 V19"/>',
    "disc": '<circle cx="12" cy="12" r="8.5"/><circle cx="12" cy="12" r="2.5"/>',
    "home": '<path d="M4.5 11 L12 4.5 L19.5 11 M6.5 9.5 V19.5 H17.5 V9.5"/>',
    "desktop": '<rect x="3.5" y="4.5" width="17" height="11.5" rx="2"/><path d="M12 16 V19.5 M8.5 19.5 H15.5"/>',
    "download": '<path d="M12 4.5 V15 M7.5 10.5 L12 15 L16.5 10.5 M5 19.5 H19"/>',
    "share": '<circle cx="7" cy="12" r="2.2"/><circle cx="17" cy="6.5" r="2.2"/><circle cx="17" cy="17.5" r="2.2"/><path d="M9 11 L15 7.5 M9 13 L15 16.5"/>',
    "template": '<rect x="4.5" y="4.5" width="15" height="15" rx="2.5" stroke-dasharray="3 2.6"/>',
    "network": '<circle cx="12" cy="12" r="8.5"/><path d="M3.5 12 H20.5 M12 3.5 C9 7 9 17 12 20.5 C15 17 15 7 12 3.5"/>',
    "trash": '<path d="M4.5 7 H19.5 M9.5 7 V4.5 H14.5 V7 M6.5 7 L7.5 19.5 H16.5 L17.5 7"/>',
    "trash-full": '<path d="M4.5 7 H19.5 M9.5 7 V4.5 H14.5 V7 M6.5 7 L7.5 19.5 H16.5 L17.5 7 M10 11 V16 M14 11 V16"/>',
    "star": '<path d="M12 4 L14.4 9 L19.8 9.6 L15.8 13.3 L16.9 18.7 L12 16 L7.1 18.7 L8.2 13.3 L4.2 9.6 L9.6 9 Z"/>',
}

# A file: the glyph on a soft grey tile, lighter at the top, as the Music player's covers.
def tile(glyph):
    return f'''<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 64 64">
  <defs>
    <linearGradient id="g" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="#5a5a5e"/>
      <stop offset="1" stop-color="#3e3e41"/>
    </linearGradient>
  </defs>
  <rect x="6" y="6" width="52" height="52" rx="13" fill="url(#g)"/>
  <rect x="6.5" y="6.5" width="51" height="51" rx="12.5" fill="none" stroke="#ffffff" stroke-opacity="0.08"/>
  <g transform="translate(17 17) scale(1.25)" fill="none" stroke="{INK}" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round">{GLYPHS[glyph]}</g>
</svg>
'''

# A folder: a grey folder, its back a shade darker, with the glyph (if any) on its front.
def folder(glyph=None):
    mark = ""
    if glyph:
        mark = f'\n  <g transform="translate(23 26) scale(0.75)" fill="none" stroke="{INK}" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" opacity="0.9">{GLYPHS[glyph]}</g>'
    return f'''<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 64 64">
  <defs>
    <linearGradient id="f" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="#8a8a8f"/>
      <stop offset="1" stop-color="#5e5e62"/>
    </linearGradient>
  </defs>
  <path d="M6 15 A5 5 0 0 1 11 10 H24 L29 15 H53 A5 5 0 0 1 58 20 V48 A5 5 0 0 1 53 53 H11 A5 5 0 0 1 6 48 Z" fill="#4a4a4d"/>
  <rect x="6" y="20" width="52" height="33" rx="6" fill="url(#f)"/>
  <rect x="6.5" y="20.5" width="51" height="32" rx="5.5" fill="none" stroke="#ffffff" stroke-opacity="0.12"/>{mark}
</svg>
'''

MIMETYPES = {
    "audio-x-generic": "audio",
    "video-x-generic": "video",
    "image-x-generic": "image",
    "text-x-generic": "text",
    "text-x-generic-template": "template",
    "text-x-script": "code",
    "text-html": "code",
    "application-x-generic": "generic",
    "application-x-executable": "program",
    "application-x-sharedlib": "program",
    "package-x-generic": "archive",
    "x-office-document": "document",
    "x-office-document-template": "document",
    "application-pdf": "document",
    "x-office-spreadsheet": "sheet",
    "x-office-spreadsheet-template": "sheet",
    "x-office-presentation": "slides",
    "x-office-presentation-template": "slides",
    "font-x-generic": "font",
    "application-x-cd-image": "disc",
    "application-x-firmware": "program",
    "inode-x-generic": "generic",
}

PLACES = {
    "folder": None,
    "folder-open": None,
    "folder-documents": "document",
    "folder-download": "download",
    "folder-music": "audio",
    "folder-pictures": "image",
    "folder-videos": "video",
    "folder-publicshare": "share",
    "folder-templates": "template",
    "folder-remote": "network",
    "folder-saved-search": "star",
    "user-home": "home",
    "user-desktop": "desktop",
    "user-bookmarks": "star",
}

TRASH = {"user-trash": "trash", "user-trash-full": "trash-full"}

INDEX = """[Icon Theme]
Name=Graphite
Comment=Files and folders in Graphite's look, over Adwaita (scripts/gen-file-icons.py)
Inherits=Adwaita,hicolor
Directories=scalable/places,scalable/mimetypes

[scalable/places]
Context=Places
Size=64
MinSize=8
MaxSize=512
Type=Scalable

[scalable/mimetypes]
Context=MimeTypes
Size=64
MinSize=8
MaxSize=512
Type=Scalable
"""


def write(folder_name, name, text):
    path = os.path.join(TARGET, "scalable", folder_name, name + ".svg")
    with open(path, "w") as out:
        out.write(text)


def main():
    shutil.rmtree(TARGET, ignore_errors=True)
    for sub in ("places", "mimetypes"):
        os.makedirs(os.path.join(TARGET, "scalable", sub))
    with open(os.path.join(TARGET, "index.theme"), "w") as out:
        out.write(INDEX)
    for name, glyph in MIMETYPES.items():
        write("mimetypes", name, tile(glyph))
    for name, glyph in PLACES.items():
        write("places", name, folder(glyph))
    for name, glyph in TRASH.items():
        write("places", name, tile(glyph))
    print("wrote " + TARGET)


main()
