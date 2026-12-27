#!/system/bin/sh
# Echo fix: mount the audio policy before audioserver starts, see audiofix.sh.
sh "${0%/*}/audiofix.sh" boot
