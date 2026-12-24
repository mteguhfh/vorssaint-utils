#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# Disabled in the SaintBar for Intel Mac fork: the upstream uninstaller
# targets the official Vorssaint app, which this fork must never remove.
# To uninstall SaintBar, quit it and move "SaintBar for Intel Mac.app"
# from /Applications to the Trash.
echo "SaintBar fork: upstream uninstaller disabled. Move 'SaintBar for Intel Mac.app' to Trash manually." >&2
exit 1
