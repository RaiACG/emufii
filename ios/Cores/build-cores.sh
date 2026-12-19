#!/bin/bash
# Builds every libretro core the iOS app runs, as a dylib in Cores/dist, for real devices (arm64).
# Needs a Mac with Xcode, CMake and git. Sources are cloned into Cores/src (not committed).
#
#   Cores/build-cores.sh            all cores
#   Cores/build-cores.sh mgba       just one: supafaust, fceumm, gambatte or mgba
#
# A core that fails to build is reported and skipped, so one broken upstream does not stop the rest.
# The script fails only when nothing was built.
set -u
cd "$(dirname "$0")"
ROOT="$PWD"
SRC="$ROOT/src"
DIST="$ROOT/dist"
JOBS="$(sysctl -n hw.ncpu 2>/dev/null || echo 4)"
mkdir -p "$SRC" "$DIST"
REPORT="$DIST/BUILD-REPORT.txt"
: > "$REPORT"

./fetch-libretro-header.sh || exit 1

built=()
failed=()

clone() {  # name url
  if [ ! -d "$SRC/$1/.git" ]; then
    git clone --depth 1 "$2" "$SRC/$1" || return 1
  fi
}

# Runs `make` the libretro way and copies the resulting *_libretro_ios.dylib to dist/<name>_libretro.dylib.
make_core() {  # name url makefile-dir
  local name="$1" url="$2" dir="${3:-.}"
  clone "$name" "$url" || return 1
  ( cd "$SRC/$name/$dir" && make -f Makefile.libretro platform=ios-arm64 -j"$JOBS" ) || return 1
  local out
  out="$(find "$SRC/$name" -name "${name}_libretro*.dylib" -print -quit)"
  [ -n "$out" ] || { echo "no ${name}_libretro dylib was produced"; return 1; }
  cp "$out" "$DIST/${name}_libretro.dylib"
}

build_supafaust() {
  ./supafaust/fetch.sh || return 1
  cmake -S supafaust -B supafaust/build \
    -DCMAKE_SYSTEM_NAME=iOS -DCMAKE_OSX_SYSROOT=iphoneos -DCMAKE_OSX_ARCHITECTURES=arm64 \
    -DCMAKE_OSX_DEPLOYMENT_TARGET=16.0 -DCMAKE_BUILD_TYPE=Release \
    -DDIST_DIR="$DIST" || return 1
  cmake --build supafaust/build -j"$JOBS" || return 1
  [ -f "$DIST/supafaust_libretro.dylib" ]
}

build_fceumm()   { make_core fceumm   https://github.com/libretro/libretro-fceumm; }
build_gambatte() { make_core gambatte https://github.com/libretro/gambatte-libretro; }
build_mgba()     { make_core mgba     https://github.com/libretro/mgba; }

want=("$@")
[ ${#want[@]} -eq 0 ] && want=(supafaust fceumm gambatte mgba)

for core in "${want[@]}"; do
  echo "=== $core ==="
  if "build_$core"; then
    built+=("$core")
    echo "built   $core" >> "$REPORT"
  else
    failed+=("$core")
    echo "FAILED  $core" >> "$REPORT"
  fi
done

echo
cat "$REPORT"
ls -l "$DIST"/*.dylib 2>/dev/null
[ ${#built[@]} -gt 0 ]
