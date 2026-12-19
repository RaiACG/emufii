// See RetroHost.h. The environment callbacks and option set follow the Android SnesCore
// (native/cores/snes/snes_core.cpp) so the core behaves the same on both platforms.

#import "RetroHost.h"

#include <atomic>
#include <cstdarg>
#include <cstdio>
#include <cstring>
#include <map>
#include <mutex>
#include <string>
#include <vector>

extern "C" {
#include "libretro.h"  // from the Supafaust checkout, see Cores/supafaust/fetch.sh
}

namespace {

// Same values the Android build pins (SnesCore::supafaustOptions, one player).
const std::map<std::string, std::string> kOptions = {
    {"supafaust_region", "auto"},
    {"supafaust_frame_begin_vblank", "enabled"},
    {"supafaust_run_ahead", "disabled"},
    {"supafaust_multitap", "disabled"},
    {"supafaust_cx4_clock_rate", "100"},
    {"supafaust_superfx_clock_rate", "100"},
    {"supafaust_superfx_icache", "disabled"},
    {"supafaust_audio_rate", "disabled"},
    {"supafaust_pixel_format", "rgb565"},
    {"supafaust_h_filter", "phr256blend_auto512"},
    {"supafaust_deinterlacer", "bob_offset"},
    {"supafaust_correct_aspect", "enabled"},
    {"supafaust_slstart", "0"},
    {"supafaust_slend", "223"},
    {"supafaust_slstartp", "0"},
    {"supafaust_slendp", "238"},
    {"supafaust_thread_affinity_emu", "0x0"},
    {"supafaust_thread_affinity_ppu", "0x0"},
    {"supafaust_renderer", "st"},
};

constexpr size_t kRingFrames = 16384;  // power of two, stereo frames

struct State {
  std::string systemDir, saveDir, srmPath;
  std::map<std::string, std::string> defaults;
  retro_pixel_format pixelFormat = RETRO_PIXEL_FORMAT_RGB565;
  std::atomic<uint16_t> pad{0};
  bool loaded = false;
  std::vector<uint8_t> rom;

  // Latest frame, BGRA (XRGB8888 little endian), published under `frameLock`.
  std::mutex frameLock;
  std::vector<uint8_t> frame;
  int frameW = 0, frameH = 0;

  // Single producer (emulation thread), single consumer (audio render thread).
  int16_t ring[kRingFrames * 2];
  std::atomic<size_t> head{0}, tail{0};

  double fps = 60.0, rate = 32040.0;
};

State g;

void logPrintf(enum retro_log_level level, const char* fmt, ...) {
  if (level < RETRO_LOG_WARN) return;
  char buf[512];
  va_list ap;
  va_start(ap, fmt);
  vsnprintf(buf, sizeof buf, fmt, ap);
  va_end(ap);
  NSLog(@"[supafaust] %s", buf);
}

bool onEnvironment(unsigned cmd, void* data) {
  switch (cmd) {
    case RETRO_ENVIRONMENT_GET_LOG_INTERFACE:
      static_cast<retro_log_callback*>(data)->log = logPrintf;
      return true;
    case RETRO_ENVIRONMENT_GET_SYSTEM_DIRECTORY:
    case RETRO_ENVIRONMENT_GET_CORE_ASSETS_DIRECTORY:
      *static_cast<const char**>(data) = g.systemDir.c_str();
      return true;
    case RETRO_ENVIRONMENT_GET_SAVE_DIRECTORY:
      *static_cast<const char**>(data) = g.saveDir.c_str();
      return true;
    case RETRO_ENVIRONMENT_SET_PIXEL_FORMAT: {
      auto f = *static_cast<const retro_pixel_format*>(data);
      if (f != RETRO_PIXEL_FORMAT_RGB565 && f != RETRO_PIXEL_FORMAT_XRGB8888) return false;
      g.pixelFormat = f;
      return true;
    }
    case RETRO_ENVIRONMENT_GET_CAN_DUPE:
      *static_cast<bool*>(data) = true;
      return true;
    case RETRO_ENVIRONMENT_GET_INPUT_BITMASKS:
      return true;
    case RETRO_ENVIRONMENT_GET_FASTFORWARDING:
      *static_cast<bool*>(data) = false;
      return true;
    case RETRO_ENVIRONMENT_GET_CORE_OPTIONS_VERSION:
      *static_cast<unsigned*>(data) = 0;  // legacy SET_VARIABLES only
      return true;
    case RETRO_ENVIRONMENT_SET_VARIABLES: {
      // "Description; first|second|...": the first value is the default.
      for (auto* v = static_cast<const retro_variable*>(data); v && v->key; ++v) {
        std::string s = v->value ? v->value : "";
        auto semi = s.find("; ");
        std::string vals = semi == std::string::npos ? s : s.substr(semi + 2);
        g.defaults[v->key] = vals.substr(0, vals.find('|'));
      }
      return true;
    }
    case RETRO_ENVIRONMENT_GET_VARIABLE: {
      auto* v = static_cast<retro_variable*>(data);
      auto it = kOptions.find(v->key);
      if (it != kOptions.end()) { v->value = it->second.c_str(); return true; }
      auto d = g.defaults.find(v->key);
      if (d != g.defaults.end()) { v->value = d->second.c_str(); return true; }
      v->value = nullptr;
      return false;
    }
    case RETRO_ENVIRONMENT_GET_VARIABLE_UPDATE:
      *static_cast<bool*>(data) = false;
      return true;
    case RETRO_ENVIRONMENT_SET_CONTROLLER_INFO:
      return true;
    default:
      return false;
  }
}

void onVideo(const void* data, unsigned w, unsigned h, size_t pitch) {
  if (!data || !w || !h) return;  // a duped frame: keep the last one
  std::lock_guard<std::mutex> lock(g.frameLock);
  g.frame.resize(size_t(w) * h * 4);
  g.frameW = int(w);
  g.frameH = int(h);
  uint32_t* out = reinterpret_cast<uint32_t*>(g.frame.data());
  for (unsigned y = 0; y < h; ++y) {
    const uint8_t* line = static_cast<const uint8_t*>(data) + y * pitch;
    if (g.pixelFormat == RETRO_PIXEL_FORMAT_RGB565) {
      const uint16_t* s = reinterpret_cast<const uint16_t*>(line);
      for (unsigned x = 0; x < w; ++x) {
        uint16_t p = s[x];
        uint32_t r = (p >> 11) & 0x1f, gr = (p >> 5) & 0x3f, b = p & 0x1f;
        r = (r << 3) | (r >> 2);
        gr = (gr << 2) | (gr >> 4);
        b = (b << 3) | (b >> 2);
        out[y * w + x] = 0xff000000u | (r << 16) | (gr << 8) | b;
      }
    } else {
      std::memcpy(out + size_t(y) * w, line, size_t(w) * 4);
    }
  }
}

size_t onAudioBatch(const int16_t* d, size_t frames) {
  size_t head = g.head.load(std::memory_order_relaxed);
  size_t tail = g.tail.load(std::memory_order_acquire);
  size_t room = kRingFrames - (head - tail);
  size_t n = frames < room ? frames : room;  // drop on overrun rather than block the core
  for (size_t i = 0; i < n; ++i) {
    size_t slot = ((head + i) & (kRingFrames - 1)) * 2;
    g.ring[slot] = d[i * 2];
    g.ring[slot + 1] = d[i * 2 + 1];
  }
  g.head.store(head + n, std::memory_order_release);
  return frames;
}

void onAudioSample(int16_t l, int16_t r) {
  int16_t pair[2] = {l, r};
  onAudioBatch(pair, 1);
}

void onPoll() {}

int16_t onInputState(unsigned port, unsigned device, unsigned, unsigned id) {
  if (port != 0 || device != RETRO_DEVICE_JOYPAD) return 0;
  uint16_t pad = g.pad.load(std::memory_order_relaxed);
  if (id == RETRO_DEVICE_ID_JOYPAD_MASK) return int16_t(pad & 0x0FFF);
  return id < 12 ? int16_t((pad >> id) & 1) : 0;
}

NSError* fail(NSString* message) {
  return [NSError errorWithDomain:@"eu.emufii.retro" code:1 userInfo:@{NSLocalizedDescriptionKey : message}];
}

}  // namespace

@implementation RetroHost {
  BOOL _running;
}

+ (RetroHost*)shared {
  static RetroHost* host;
  static dispatch_once_t once;
  dispatch_once(&once, ^{ host = [RetroHost new]; });
  return host;
}

- (double)framesPerSecond { return g.fps; }
- (double)sampleRate { return g.rate; }
- (BOOL)isRunning { return _running; }

- (BOOL)startWithRomPath:(NSString*)romPath
               systemDir:(NSString*)systemDir
                 saveDir:(NSString*)saveDir
                   error:(NSError**)error {
  if (_running) [self stop];

  NSData* romData = [NSData dataWithContentsOfFile:romPath];
  if (!romData.length) {
    if (error) *error = fail(@"The game file could not be read.");
    return NO;
  }
  g.systemDir = systemDir.UTF8String;
  g.saveDir = saveDir.UTF8String;
  g.srmPath = [[saveDir stringByAppendingPathComponent:
                [[romPath.lastPathComponent stringByDeletingPathExtension] stringByAppendingString:@".srm"]]
                UTF8String];
  g.rom.assign(static_cast<const uint8_t*>(romData.bytes),
               static_cast<const uint8_t*>(romData.bytes) + romData.length);
  g.defaults.clear();
  g.pixelFormat = RETRO_PIXEL_FORMAT_RGB565;
  g.pad = 0;
  g.head = 0;
  g.tail = 0;
  { std::lock_guard<std::mutex> lock(g.frameLock); g.frame.clear(); }

  retro_set_environment(onEnvironment);
  retro_init();
  retro_set_video_refresh(onVideo);
  retro_set_audio_sample(onAudioSample);
  retro_set_audio_sample_batch(onAudioBatch);
  retro_set_input_poll(onPoll);
  retro_set_input_state(onInputState);

  retro_game_info game{};
  std::string path = romPath.UTF8String;
  game.path = path.c_str();
  game.data = g.rom.data();
  game.size = g.rom.size();
  if (!retro_load_game(&game)) {
    retro_deinit();
    if (error) *error = fail(@"The core refused this game file.");
    return NO;
  }
  g.loaded = true;
  retro_set_controller_port_device(0, RETRO_DEVICE_JOYPAD);
  retro_set_controller_port_device(1, RETRO_DEVICE_JOYPAD);

  retro_system_av_info av{};
  retro_get_system_av_info(&av);
  if (av.timing.fps > 1) g.fps = av.timing.fps;
  if (av.timing.sample_rate > 1) g.rate = av.timing.sample_rate;

  // Battery RAM from the last session.
  NSData* srm = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:g.srmPath.c_str()]];
  void* ram = retro_get_memory_data(RETRO_MEMORY_SAVE_RAM);
  size_t ramSize = retro_get_memory_size(RETRO_MEMORY_SAVE_RAM);
  if (srm && ram && ramSize) std::memcpy(ram, srm.bytes, MIN(ramSize, srm.length));

  _running = YES;
  return YES;
}

- (void)persistSave {
  if (!g.loaded) return;
  void* ram = retro_get_memory_data(RETRO_MEMORY_SAVE_RAM);
  size_t size = retro_get_memory_size(RETRO_MEMORY_SAVE_RAM);
  if (!ram || !size) return;
  NSData* data = [NSData dataWithBytes:ram length:size];
  [data writeToFile:[NSString stringWithUTF8String:g.srmPath.c_str()] atomically:YES];
}

- (void)stop {
  if (!_running) return;
  _running = NO;
  [self persistSave];
  if (g.loaded) retro_unload_game();
  g.loaded = false;
  retro_deinit();
}

- (void)runFrame {
  if (_running) retro_run();
}

- (void)setPad:(uint16_t)mask { g.pad.store(mask & 0x0FFF, std::memory_order_relaxed); }

- (CGImageRef)copyFrameImage {
  std::lock_guard<std::mutex> lock(g.frameLock);
  if (g.frame.empty() || !g.frameW || !g.frameH) return NULL;
  CFDataRef data = CFDataCreate(NULL, g.frame.data(), CFIndex(g.frame.size()));
  CGDataProviderRef provider = CGDataProviderCreateWithCFData(data);
  CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
  CGImageRef image = CGImageCreate(size_t(g.frameW), size_t(g.frameH), 8, 32, size_t(g.frameW) * 4, space,
                                   kCGImageAlphaNoneSkipFirst | kCGBitmapByteOrder32Little, provider, NULL,
                                   false, kCGRenderingIntentDefault);
  CGColorSpaceRelease(space);
  CGDataProviderRelease(provider);
  CFRelease(data);
  return image;
}

- (size_t)readAudio:(int16_t*)dst frames:(size_t)frames {
  size_t tail = g.tail.load(std::memory_order_relaxed);
  size_t head = g.head.load(std::memory_order_acquire);
  size_t avail = head - tail;
  size_t n = frames < avail ? frames : avail;
  for (size_t i = 0; i < n; ++i) {
    size_t slot = ((tail + i) & (kRingFrames - 1)) * 2;
    dst[i * 2] = g.ring[slot];
    dst[i * 2 + 1] = g.ring[slot + 1];
  }
  g.tail.store(tail + n, std::memory_order_release);
  return n;
}

@end
