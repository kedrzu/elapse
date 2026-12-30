# The disk image's window, for dmgbuild (scripts/dmg.sh). It writes the layout itself, without
# Finder, so it works on a CI runner with nobody logged in.
#
# The picture is drawn to fit the window, the icon positions and the sizes of icons and text below.
# After changing one, change Tools/RenderDMGBackground.swift and run `make dmg-background`. Never set hide_extensions:
# it puts com.apple.FinderInfo on the app, and an app with it fails its signature check.

files = [defines["app"]]  # noqa: F821 (dmgbuild provides `defines`)
symlinks = {"Applications": "/Applications"}
background = defines["background"]  # noqa: F821

# LZFSE: every macOS Elapse runs on reads it.
format = "ULFO"

# The title bar is part of it: 28 pt above the 600x400 picture.
window_rect = ((200, 200), (600, 428))
default_view = "icon-view"
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False

icon_size = 128
text_size = 13
icon_locations = {"Elapse.app": (160, 190), "Applications": (440, 190)}
