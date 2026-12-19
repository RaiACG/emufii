// Emufii for iOS: a libretro host that loads one core at a time from a dylib inside the app bundle.
//
// This is the same design as the Android app's SnesCore (native/cores/snes/snes_core.cpp). iOS
// allows dlopen of a library that is signed into the app bundle, which is how every core ships.
// Nothing in this header exposes C++, so Swift can import it through the bridging header.

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

NS_ASSUME_NONNULL_BEGIN

/// One instance per process: libretro callbacks carry no user pointer.
@interface RetroHost : NSObject

@property (class, readonly) RetroHost *shared;

/// Frames per second and audio sample rate the core reported after loading a game.
@property (readonly) double framesPerSecond;
@property (readonly) double sampleRate;
/// Display aspect ratio (width / height) the core asked for.
@property (readonly) double aspectRatio;
@property (readonly, getter=isRunning) BOOL running;

/// Loads the core at `corePath`, then the game at `romPath`. `options` answers the core's option
/// queries; anything it does not list gets the core's own default. Fails with `error` filled in.
- (BOOL)startWithCorePath:(NSString *)corePath
                  romPath:(NSString *)romPath
                systemDir:(NSString *)systemDir
                  saveDir:(NSString *)saveDir
                  options:(NSDictionary<NSString *, NSString *> *)options
                    error:(NSError * _Nullable * _Nullable)error;

/// Writes battery RAM, unloads the game and the core.
- (void)stop;

/// Runs one emulated frame. Call from a single thread.
- (void)runFrame;

/// Sets the buttons held on the first controller (RETRO_DEVICE_ID_JOYPAD bits 0-11). Any thread.
- (void)setPad:(uint16_t)mask;

/// Writes battery RAM to `<saveDir>/<rom name>.srm` now (call when the app goes to the background).
- (void)persistSave;

/// The latest finished frame as a BGRA image, or NULL before the first frame. Any thread.
- (nullable CGImageRef)copyFrameImage CF_RETURNS_RETAINED;

/// Copies up to `frames` stereo frames (interleaved int16) into `dst`; returns how many were copied.
- (size_t)readAudio:(int16_t *)dst frames:(size_t)frames;

@end

NS_ASSUME_NONNULL_END
