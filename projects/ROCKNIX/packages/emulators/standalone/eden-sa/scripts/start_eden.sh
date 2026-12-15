#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Copyright (C) 2022-present JELOS (https://github.com/JustEnoughLinuxOS)
# Copyright (C) 2024-present ROCKNIX (https://github.com/ROCKNIX)

# Allow a user storage version of this script to run instead (if provided)
[[ -x "/storage/.config/eden/start_eden.sh" ]] && exec "/storage/.config/eden/start_eden.sh" "$@"

. /etc/profile

# libmali's Vulkan driver cannot initialize Eden's renderer
if [ -x "/usr/bin/gpudriver" ] && [ "$(/usr/bin/gpudriver)" = "libmali" ]; then
    text_viewer -w -f 64 -t "Panfrost Required" -m "Eden needs the Panfrost GPU driver. Set System Settings > GPU Driver to panfrost, reboot and try again."
    exit 0
fi

CONF_DIR="/storage/.config/eden"
CONF_FILE="${CONF_DIR}/qt-config.ini"
BIOS_DIR="/storage/roms/bios/eden"

# First run: copy the default configuration
if [ ! -d "${CONF_DIR}" ]; then
    mkdir -p "${CONF_DIR}"
    cp -r /usr/config/eden/* "${CONF_DIR}/" 2>/dev/null
fi
if [ ! -f "${CONF_FILE}" ] && [ -f /usr/config/eden/qt-config.ini ]; then
    cp /usr/config/eden/qt-config.ini "${CONF_FILE}"
fi

# Preserve existing data before linking the shared BIOS and save folders.
merge_eden_directory() {
    local source="$1" target="$2" entry destination
    mkdir -p "$target" || return 1
    for entry in "$source"/* "$source"/.[!.]* "$source"/..?*; do
        [ -e "$entry" ] || [ -L "$entry" ] || continue
        destination="$target/${entry##*/}"
        if [ -d "$entry" ] && [ ! -L "$entry" ] && [ -d "$destination" ] && [ ! -L "$destination" ]; then
            merge_eden_directory "$entry" "$destination" || return 1
        elif [ ! -e "$destination" ] && [ ! -L "$destination" ]; then
            cp -a "$entry" "$destination" || return 1
        fi
    done
}

link_eden_directory() {
    local source="$1" target="$2" backup
    mkdir -p "$target" "$(dirname "$source")"
    if [ -L "$source" ]; then
        [ "$(readlink "$source")" = "$target" ] && return 0
        [ ! -d "$source" ] || merge_eden_directory "$source" "$target" || return 1
    elif [ -d "$source" ]; then
        merge_eden_directory "$source" "$target" || return 1
    fi
    if [ -e "$source" ] || [ -L "$source" ]; then
        backup="${source}.before-link.$(date +%s).$$"
        mv "$source" "$backup" || return 1
    fi
    ln -s "$target" "$source"
}

# Keep Eden's data in one place and expose keys and NAND (firmware, saves)
# under roms/bios/eden so they can be reached over the network share.
link_eden_directory /storage/.local/share/eden "${CONF_DIR}" || exit 1
link_eden_directory "${CONF_DIR}/nand" "${BIOS_DIR}/nand" || exit 1
link_eden_directory "${CONF_DIR}/keys" "${BIOS_DIR}/keys" || exit 1

# Per-system / per-game internal resolution from EmulationStation
GAME=$(echo "${1}" | sed "s#^/.*/##")
PLATFORM=$(echo "${2:-switch}" | sed "s#^/.*/##")
RESOLUTION=$(get_setting internal_resolution "${PLATFORM}" "${GAME}")
if [ -n "${1:-}" ] && [ -n "${RESOLUTION}" ] && [ "${RESOLUTION}" != "default" ]; then
    sed -i "s/^resolution_setup\\\\default=.*/resolution_setup\\\\default=false/; s/^resolution_setup=.*/resolution_setup=${RESOLUTION}/" "${CONF_FILE}"
fi

# Mali (libmali and Panfrost) has no accelerated X11, so stay on Wayland there.
case "${HW_DEVICE}" in
    RK3566|RK3576|RK3588|S922X)
        export QT_QPA_PLATFORM=wayland
        ;;
    *)
        export QT_QPA_PLATFORM=xcb
        ;;
esac

# Eden does not work with the pipewire audio driver yet
export SDL_AUDIODRIVER=pulseaudio

set_kill set "-9 eden"

if [ -n "${1:-}" ]; then
    /usr/bin/eden -f -g "$1"
else
    /usr/bin/eden
fi
