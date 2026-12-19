#!/bin/sh
# Clones Supafaust (Mednafen snes_faust, libretro port) into ./checkout at the commit the Android
# build uses (docs/third-party-licenses.md: Supafaust 642d1d1b6684). Its sources are GPL and are
# not copied into this repository.
set -eu
cd "$(dirname "$0")"

REPO="${SUPAFAUST_REPO:-https://github.com/libretro/supafaust}"
COMMIT="642d1d1b6684"

if [ -d checkout/.git ]; then
  echo "checkout/ already exists"
else
  git clone "$REPO" checkout
fi
git -C checkout checkout "$COMMIT"
echo "Supafaust is at $(git -C checkout rev-parse --short=12 HEAD)"
