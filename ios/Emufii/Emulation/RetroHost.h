// Emufii for iOS: a libretro host for one statically linked core (Supafaust, SNES).
//
// The Android app loads the core with dlopen (native/cores/snes/snes_core.cpp). iOS does not
// let an app load a library it did not ship signed inside its bundle, so here the core is
// linked into the app and this file calls its retro_* functions directly. Nothing in this
// header exposes C++, so Swift can import it through the bridging header.

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

NS_ASSUME_NONNULL_BEGIN

/// Joypad bits, the same layout as the Android app (RETRO_DEVICE_ID_JOYPAD ids).
typedef NS_OPTIONS(uint16_t, RetroPad) {
    RetroPadB      = 1 << 0,
    RetroPadY      = 1 << 1,
    RetroPadSelect = 1 << 2,
    RetroPadStart  = 1 << 3,
    RetroPadUp     = 1 << 4,
    RetroPadDown   = 1 << 5,
    RetroPadLeft   = 1 << 6,
    RetroPadRight  = 1 << 7,
    RetroPadA      = 1 << 8,
    RetroPadX      = 1 << 9,
    RetroPadL      = 1 << 10,
    RetroPadR      = 1 << 11,
};

/// One instance per process: libretro callbacks carry no user pointer.
@interface RetroHost : NSObject

@property (class, readonly) RetroHost *shared;

/// Frames per second and audio sample rate the core reported after loading a game.
@property (readonly) double framesPerSecond;
@property (readonly) double sampleRate;
@property (readonly, getter=isRunning) BOOL running;

/// Loads `romPath`. `systemDir` and `saveDir` must exist. Returns NO and fills `error` on failure.
- (BOOL)startWithRomPath:(NSString *)romPath
               systemDir:(NSString *)systemDir
                 saveDir:(NSString *)saveDir
                   error:(NSError * _Nullable * _Nullable)error;

/// Writes battery RAM, unloads the game and deinitialises the core.
- (void)stop;

/// Runs one emulated frame. Call from a single thread.
- (void)runFrame;

/// Sets the buttons held on the first controller. Safe from any thread.
- (void)setPad:(uint16_t)mask;

/// Writes battery RAM to `<saveDir>/<rom name>.srm` now (call when the app goes to the background).
- (void)persistSave;

/// The latest finished frame as a BGRA image, or NULL before the first frame. Safe from any thread.
- (nullable CGImageRef)copyFrameImage CF_RETURNS_RETAINED;

/// Copies up to `frames` stereo frames (interleaved int16) into `dst`; returns how many were copied.
- (size_t)readAudio:(int16_t *)dst frames:(size_t)frames;

@end

NS_ASSUME_NONNULL_END
