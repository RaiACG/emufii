#!/bin/sh
# libretro.h (MIT licence) is what RetroHost.mm is compiled against. It comes from libretro-common.
set -eu
cd "$(dirname "$0")"
mkdir -p include
if [ ! -s include/libretro.h ]; then
  curl -fsSL -o include/libretro.h \
    https://raw.githubusercontent.com/libretro/libretro-common/master/include/libretro.h
fi
test -s include/libretro.h
