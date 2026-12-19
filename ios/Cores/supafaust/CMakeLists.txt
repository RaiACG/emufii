# Supafaust as a dylib for iOS, the counterpart of the Android build
# (android-3.0/project/native/cores/snes/CMakeLists.txt). The app loads it with dlopen.
cmake_minimum_required(VERSION 3.20)
project(emufii_supafaust_ios CXX)

set(SUPAFAUST_DIR "${CMAKE_CURRENT_SOURCE_DIR}/checkout" CACHE PATH "Supafaust checkout made by fetch.sh")
set(DIST_DIR "${CMAKE_CURRENT_SOURCE_DIR}/../dist" CACHE PATH "Where finished dylibs go")
if(NOT EXISTS "${SUPAFAUST_DIR}/mednafen/snes_faust/snes.cpp")
  message(FATAL_ERROR "SUPAFAUST_DIR does not hold a Supafaust checkout: run fetch.sh first")
endif()

set(M "${SUPAFAUST_DIR}/mednafen")
# Source list of the pinned commit, same as the Android CMakeLists (POSIX threading).
add_library(supafaust SHARED
  ${M}/mednafen.cpp ${M}/endian.cpp ${M}/git.cpp ${M}/error.cpp ${M}/settings.cpp
  ${M}/mempatcher.cpp ${M}/state.cpp ${M}/string/string.cpp ${M}/Stream.cpp
  ${M}/FileStream.cpp ${M}/VirtualFS.cpp ${M}/NativeVFS.cpp ${M}/ExtMemStream.cpp
  ${M}/MemoryStream.cpp ${M}/sound/DSPUtility.cpp ${M}/sound/OwlResampler.cpp
  ${M}/video/convert.cpp ${M}/video/Deinterlacer_Blend.cpp ${M}/video/Deinterlacer_Simple.cpp
  ${M}/video/Deinterlacer.cpp ${M}/video/surface.cpp ${M}/cheat_formats/snes.cpp
  ${M}/hash/sha1.cpp ${M}/hash/sha256.cpp ${M}/MTStreamReader.cpp
  ${M}/mthreading/MThreading_POSIX.cpp
  ${M}/snes_faust/apu.cpp ${M}/snes_faust/cpu.cpp ${M}/snes_faust/ppu.cpp
  ${M}/snes_faust/ppu_mt.cpp ${M}/snes_faust/ppu_mtrender.cpp ${M}/snes_faust/cart.cpp
  ${M}/snes_faust/input.cpp ${M}/snes_faust/snes.cpp ${M}/snes_faust/cart/dsp1.cpp
  ${M}/snes_faust/cart/dsp2.cpp ${M}/snes_faust/cart/sdd1.cpp ${M}/snes_faust/cart/cx4.cpp
  ${M}/snes_faust/cart/superfx.cpp ${M}/snes_faust/cart/sa1.cpp
  ${M}/snes_faust/cart/sa1cpu.cpp ${M}/snes_faust/msu1.cpp ${M}/snes_faust/ppu_st.cpp
  ${SUPAFAUST_DIR}/libretro.cpp)

set_target_properties(supafaust PROPERTIES
  PREFIX "" SUFFIX ".dylib" OUTPUT_NAME "supafaust_libretro"
  CXX_STANDARD 11 CXX_VISIBILITY_PRESET hidden
  LIBRARY_OUTPUT_DIRECTORY "${DIST_DIR}")
target_include_directories(supafaust PRIVATE ${SUPAFAUST_DIR} ${M} ${M}/include)
# Upstream flags; no -ffast-math, as on Android. libretro.h marks the retro_* entry points
# visible, so hidden visibility for the rest is fine.
target_compile_definitions(supafaust PRIVATE
  LSB_FIRST PSS_STYLE=1 __LIBRETRO__ WANT_SNES_FAUST_EMU _GNU_SOURCE=1
  "GIT_VERSION=\" 642d1d1\"")
target_compile_options(supafaust PRIVATE -fsigned-char -fwrapv -O2)
