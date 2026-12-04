# Layout of the CompyCoach install window, read by dmgbuild from
# scripts/package.sh. Every size and position here is in points, matching
# background.png (1x). background@2x.png is picked up automatically for Retina.
# Paths are relative to the repo root, where package.sh runs.
#
# Change the art size or icon spots here, then run
#   swift scripts/make-dmg-template.swift
# to redraw template@2x.png to match.

import os.path

app = defines["app"]  # noqa: F821 (dmgbuild passes it in with -D app=…)

# Contents
files = [app]
symlinks = {"Applications": "/Applications"}
hide_extensions = [os.path.basename(app)]

# Disk image
format = "UDZO"
filesystem = "HFS+"
icon = "AppIcon.icns"  # the drive icon

# Window. Finder's window size includes its title bar (32 pt on macOS 26,
# shorter on older versions, which leaves a few points below the art there).
art_size = (660, 400)
title_bar = 32
window_rect = ((200, 120), (art_size[0], art_size[1] + title_bar))
background = "dmg/background.png"
default_view = "icon-view"
show_icon_preview = False
show_item_info = False

# Icons: 128 pt, labels in 13 pt. Positions are each icon's center, measured
# from the top left of the art.
icon_size = 128
text_size = 13
arrange_by = None
icon_locations = {
    os.path.basename(app): (178, 200),
    "Applications": (457, 200),
}
