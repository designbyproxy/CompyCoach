# Runs dmgbuild (same arguments as its command line) without the background
# bookmark it normally writes.
#
# dmgbuild records the background image two ways in the window's .DS_Store: an
# old-style alias and a newer bookmark (pBBk). On macOS 26, Finder follows the
# bookmark, fails to resolve it, and shows no background. With only the alias,
# as Finder-made disk images have, the background shows. Tested with dmgbuild
# 1.6.5, the version scripts/package.sh pins.

import sys

import dmgbuild.core
from dmgbuild.__main__ import main


class _NoBookmark:
    @staticmethod
    def for_file(path):
        return None  # dmgbuild skips pBBk when the bookmark is empty


dmgbuild.core.Bookmark = _NoBookmark
sys.exit(main())
