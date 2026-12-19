#!/bin/sh
# Builds libsupafaust.a for iOS (arm64). Needs Xcode and CMake on a Mac.
#   SDK=iphoneos (default, real devices)  or  SDK=iphonesimulator (Apple-silicon simulator)
set -eu
cd "$(dirname "$0")"

SDK="${SDK:-iphoneos}"
[ -d checkout ] || ./fetch.sh

cmake -S . -B "build-$SDK" \
  -DCMAKE_SYSTEM_NAME=iOS \
  -DCMAKE_OSX_SYSROOT="$SDK" \
  -DCMAKE_OSX_ARCHITECTURES=arm64 \
  -DCMAKE_OSX_DEPLOYMENT_TARGET=16.0 \
  -DCMAKE_BUILD_TYPE=Release
cmake --build "build-$SDK" -j

# The Xcode project links ./build/libsupafaust.a; the build above writes it there.
ls -l build/libsupafaust.a
