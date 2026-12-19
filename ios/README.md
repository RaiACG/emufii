# Emufii for iOS (early port)

A SwiftUI app that mirrors the Android app's library, game cards, sessions list and settings, and
runs **NES, Super Nintendo, Game Boy, Game Boy Color and Game Boy Advance** games through libretro cores.

This is not a conversion of the Android APK: that isn't possible. It is a new iOS front end that
reuses the Android app's structure, file-type lists and coordinator protocol where they carry over.

## Get a test build (GitHub Actions)

Every push to `ios-port` that touches `ios/` runs the **iOS test build** workflow. Open the run in
the **Actions** tab and download:

- **Emufii-unsigned-ipa**: the app. It is unsigned; sign and install it with your own Apple ID using
  AltStore, SideStore or Sideloadly.
- **build-logs**: the core and app build logs, plus `BUILD-REPORT.txt` listing which cores built.

## What works

| Area | State |
| --- | --- |
| Library: cover grid, search, console filter, favourites first, add/delete games | Written |
| Game card (Play / Host / Join) | Play works for the consoles below; Host and Join are disabled |
| NES (fceumm), SNES (Supafaust, same as Android), GB/GBC (gambatte), GBA (mGBA) | Written, **not yet run** |
| Video, audio, on-screen controller per console, battery saves | Written, **not yet run** |
| Sessions: lists open rooms from the coordinator | Written, unverified against the live server |
| Settings: smoothing, haptics, licences, source link | Written |
| Online play (lockstep netplay, relays, codes) | Not ported |
| N64, DS, 3DS, GameCube, Wii, PSP, PS2, Switch | Shown in the library, can't launch |
| Friends, Discord voice, achievements, music, 3D boxes, Leap | Not ported |

**Nothing here has been run on a device.** It was written on Linux, where Xcode isn't available, so
expect compile and core-build fixes. The Actions run is how those get found.

## Build on a Mac (Xcode, CMake, XcodeGen)

```sh
cd ios
Cores/build-cores.sh        # clones and builds every core into Cores/dist (one core: build-cores.sh mgba)
xcodegen generate           # makes Emufii.xcodeproj from project.yml
open Emufii.xcodeproj       # pick your team under Signing & Capabilities, then run
```

Add game files you own to the app's **ROMs** folder in the Files app, or use the **+** button in the Library.

## How the pieces map to Android

| Android | iOS |
| --- | --- |
| `library/Console.kt`, `Rom.kt` | `Models/Console.swift`, `Rom.swift` |
| `library/RomsRepository.kt` | `Models/RomLibrary.swift` (a folder scan instead of Storage Access) |
| `ui/screens/LibraryScreen.kt` | `Views/LibraryView.swift` |
| `ui/screens/SessionFinderScreen.kt`, `network/CoordinatorClient.kt` | `Views/SessionsView.swift`, `Network/CoordinatorClient.swift` |
| `native/cores/snes/snes_core.cpp` (dlopen) | `Emulation/RetroHost.mm` (dlopen, any libretro core) |
| `app/src/main/cpp/retro_audio.cpp` | `Emulation/AudioOutput.swift` + ring buffer in `RetroHost.mm` |

## Things to know

- **Cores are dylibs in the app bundle** (`Cores/`), loaded with `dlopen` like on Android. iOS allows
  that for libraries signed into the app. Each core exports the same `retro_*` names, so they can't be
  linked into one binary; that is why there is one dylib per core.
- **Why these cores:** they are plain libretro cores that need no JIT and no GPU backend. N64 is not
  among them: the Android N64 core is a graphics-backend port. DS, 3DS, GameCube, Wii and PSP need
  JIT and Metal or Vulkan work each, and are separate ports.
- **Netplay:** the lockstep layer in `android-3.0/project/native/lockstep` is C++ and could be reused
  with a Swift or Obj-C++ wrapper. That is the next piece for online play.
- **Licences:** Emufii is AGPL-3.0; the cores are GPL or MPL (fceumm GPL-2.0, gambatte GPL-2.0, mGBA
  MPL-2.0, Supafaust GPL-2.0-or-later). Keep their notices with any build you share. For your own
  use on your own device this needs nothing further.
- **Coordinator:** the Android app signs some requests (`network/ClientAuth.kt`). The read-only
  room list may be refused to an unsigned client; the Sessions tab shows the error if so.
