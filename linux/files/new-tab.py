# Graphite: a New Tab button in Files' (Nautilus') toolbar, beside its view buttons, as a
# browser has, and its tab bar hidden again when one tab is left (watch_tabs below). Files has
# tabs (Ctrl+T, Ctrl+Enter on a folder) but no button for them. apps/register.sh links this into
# ~/.local/share/nautilus-python/extensions; it needs Arch's nautilus-python.
#
# Nautilus has no way for an extension to add to its toolbar, so this finds each Files window
# as it opens and adds the button to the toolbar's header bar itself. Should a later Files lay
# its window out differently, nothing is found and nothing is added: Files works as before.
import gi

gi.require_version("Gtk", "4.0")
gi.require_version("Adw", "1")
from gi.repository import Adw, GLib, GObject, Gtk, Nautilus  # noqa: E402,F401

MARK = "graphite-new-tab"


def find(widget, type_name):
    if widget.__gtype__.name == type_name:
        return widget
    child = widget.get_first_child()
    while child is not None:
        found = find(child, type_name)
        if found is not None:
            return found
        child = child.get_next_sibling()
    return None


def add_button(window):
    # Only Files' own windows: its file picker (the portal's) has no tabs.
    if window.__gtype__.name != "NautilusWindow":
        return False
    toolbar = find(window, "NautilusToolbar")
    header = find(toolbar, "AdwHeaderBar") if toolbar is not None else None
    if header is None or find_marked(header):
        return False
    button = Gtk.Button(icon_name="tab-new-symbolic", tooltip_text="New Tab (Ctrl+T)",
                        action_name="win.new-tab", focus_on_click=False)
    button.set_name(MARK)
    header.pack_end(button)
    watch_tabs(window)
    return False


# Files' tab bar hides itself while there is one tab, but its own hiding stays stuck on once a
# tab has been dragged away (it thinks the tab is still on its way somewhere). So the bar shows
# while there are two tabs or more, and only while the window is wide enough for it (Files hides
# it in a narrow window).
NARROW = 682  # Files' own breakpoint, in px at scale 1


def watch_tabs(window):
    view = find(window, "AdwTabView")
    bar = find(window, "AdwTabBar")
    if view is None or bar is None:
        return
    update = lambda *_: GLib.idle_add(show_bar, window, view, bar)
    bar.set_autohide(False)
    view.connect("notify::n-pages", update)
    bar.connect("notify::visible", update)  # Files' narrow-window rule changing it
    window.connect("notify::default-width", update)
    window.connect("notify::maximized", update)
    show_bar(window, view, bar)


def show_bar(window, view, bar):
    wide = window.get_width() == 0 or window.get_width() > NARROW
    shown = view.get_n_pages() > 1 and wide
    if bar.get_visible() != shown:
        bar.set_visible(shown)
    return False


def find_marked(widget):
    if widget.get_name() == MARK:
        return True
    child = widget.get_first_child()
    while child is not None:
        if find_marked(child):
            return True
        child = child.get_next_sibling()
    return False


def windows_changed(model, position, removed, added):
    for index in range(position, position + added):
        window = model.get_item(index)
        if window is not None:
            # After Files has built the window's insides.
            GLib.idle_add(add_button, window)


toplevels = Gtk.Window.get_toplevels()
toplevels.connect("items-changed", windows_changed)
windows_changed(toplevels, 0, 0, toplevels.get_n_items())


# nautilus-python loads only modules that offer an extension.
class NewTabButton(GObject.GObject, Nautilus.MenuProvider):
    pass
