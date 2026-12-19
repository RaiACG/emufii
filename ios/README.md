# Emufii for iOS (early port)

A SwiftUI app that mirrors the Android app's library, game cards, sessions list and settings, and
runs **Super Nintendo** games through the same core the Android app uses (Supafaust, a libretro core).

This is not a conversion of the Android APK: that isn't possible. It is a new iOS front end that
reuses the Android app's structure, file-type lists and coordinator protocol where they carry over.

## What works

| Area | State |
| --- | --- |
| Library: cover grid, search, console filter, favourites first, add/delete games | Done |
| Game card (Play / Host / Join) | Play works for SNES; Host and Join are disabled |
| Playing SNES games: video, audio, touch controller, battery saves | Written, **not yet run** (see below) |
| Sessions: lists open rooms from the coordinator | Done, unverified against the live server |
| Settings: smoothing, haptics, licences, source link | Done |
| Online play (lockstep netplay, relays, codes) | Not ported |
| Other consoles (NES, N64, GB/GBA, DS, 3DS, GC, Wii, PSP) | Shown in the library, can't launch |
| Friends, Discord voice, achievements, music, 3D boxes, Leap | Not ported |

**Nothing here has been compiled.** It was written on Linux, where Xcode isn't available. Expect a
few compile fixes on the first build.

## Build (on a Mac with Xcode, CMake and XcodeGen)

```sh
cd ios
Cores/supafaust/fetch.sh          # clones Supafaust at the commit the Android app uses
Cores/supafaust/build-ios.sh      # writes Cores/supafaust/build/libsupafaust.a  (SDK=iphonesimulator for the simulator)
xcodegen generate                 # makes Emufii.xcodeproj from project.yml
open Emufii.xcodeproj             # pick your team under Signing & Capabilities, then run
```

Add game files you own to the app's **ROMs** folder in the Files app, or use the **+** button in the Library.

## How the pieces map to Android

| Android | iOS |
| --- | --- |
| `library/Console.kt`, `Rom.kt` | `Models/Console.swift`, `Rom.swift` |
| `library/RomsRepository.kt` | `Models/RomLibrary.swift` (a folder scan instead of Storage Access) |
| `ui/screens/LibraryScreen.kt` | `Views/LibraryView.swift` |
| `ui/screens/SessionFinderScreen.kt`, `network/CoordinatorClient.kt` | `Views/SessionsView.swift`, `Network/CoordinatorClient.swift` |
| `native/cores/snes/snes_core.cpp` (dlopen) | `Emulation/RetroHost.mm` (static link) |
| `app/src/main/cpp/retro_audio.cpp` | `Emulation/AudioOutput.swift` + ring buffer in `RetroHost.mm` |

## Things to know before going further

- **Why static linking:** iOS doesn't allow loading a library that wasn't signed into the app bundle, so
  the core's `retro_*` functions are called directly instead of through `dlopen`.
- **Why only SNES:** it is the one core whose Android wrapper is a plain libretro host with no
  Android-specific pieces. The others (Dolphin, Azahar, melonDS, PPSSPP, ...) need JIT or
  platform-specific graphics backends and are separate, larger ports.
- **Netplay:** the lockstep layer in `android-3.0/project/native/lockstep` is C++ and could be
  reused with a Swift or Obj-C++ wrapper; that is the next real piece of work for online play.
- **Licences:** Emufii is AGPL-3.0 and Supafaust is GPL-2.0-or-later. Keep the notices and the source
  offer with any build you distribute. Apple's App Store terms and the AGPL need care together;
  check before publishing there. Sideloading with your own certificate avoids the question.
- **Coordinator:** the Android app signs some requests (`network/ClientAuth.kt`). The read-only
  room list may be refused to an unsigned client; the Sessions tab shows the error if so.
