#!/bin/bash

# SPDX-License-Identifier: GPL-2.0-or-later
# Copyright (C) 2023 JELOS (https://github.com/JustEnoughLinuxOS)

source /etc/profile

sway_fullscreen "eden" "pidof" &

/usr/bin/start_eden.sh >/dev/null 2>&1
