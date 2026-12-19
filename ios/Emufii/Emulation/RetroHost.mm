// See RetroHost.h. The environment callbacks follow the Android SnesCore
// (native/cores/snes/snes_core.cpp), generalised to any libretro core.

#import "RetroHost.h"

#include <dlfcn.h>

#include <atomic>
#include <cstdarg>
#include <cstdio>
#include <cstring>
#include <map>
#include <mutex>
#include <string>
#include <vector>

#include "libretro.h"  // fetched by Cores/fetch-libretro-header.sh

namespace {

constexpr size_t kRingFrames = 16384;  // power of two, stereo frames

// The retro_* entry points of the loaded core.
struct Api {
  void (*set_environment)(retro_environment_t) = nullptr;
  void (*set_video_refresh)(retro_video_refresh_t) = nullptr;
  void (*set_audio_sample)(retro_audio_sample_t) = nullptr;
  void (*set_audio_sample_batch)(retro_audio_sample_batch_t) = nullptr;
  void (*set_input_poll)(retro_input_poll_t) = nullptr;
  void (*set_input_state)(retro_input_state_t) = nullptr;
  void (*init)() = nullptr;
  void (*deinit)() = nullptr;
  void (*set_controller_port_device)(unsigned, unsigned) = nullptr;
  bool (*load_game)(const retro_game_info*) = nullptr;
  void (*unload_game)() = nullptr;
  void (*run)() = nullptr;
  void (*get_system_av_info)(retro_system_av_info*) = nullptr;
  void* (*get_memory_data)(unsigned) = nullptr;
  size_t (*get_memory_size)(unsigned) = nullptr;
};

struct State {
  void* handle = nullptr;
  Api api;
  std::string systemDir, saveDir, srmPath;
  std::map<std::string, std::string> options, defaults;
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

  double fps = 60.0, rate = 32040.0, aspect = 0;
};

State g;

void logPrintf(enum retro_log_level level, const char* fmt, ...) {
  if (level < RETRO_LOG_WARN) return;
  char buf[512];
  va_list ap;
  va_start(ap, fmt);
  vsnprintf(buf, sizeof buf, fmt, ap);
  va_end(ap);
  NSLog(@"[core] %s", buf);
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
      auto it = g.options.find(v->key);
      if (it != g.options.end()) { v->value = it->second.c_str(); return true; }
      auto d = g.defaults.find(v->key);
      if (d != g.defaults.end()) { v->value = d->second.c_str(); return true; }
      v->value = nullptr;
      return false;
    }
    case RETRO_ENVIRONMENT_GET_VARIABLE_UPDATE:
      *static_cast<bool*>(data) = false;
      return true;
    case RETRO_ENVIRONMENT_SET_CONTROLLER_INFO:
    case RETRO_ENVIRONMENT_SET_INPUT_DESCRIPTORS:
    case RETRO_ENVIRONMENT_SET_SUPPORT_NO_GAME:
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

// Resolves every entry point; returns the name of the first one that is missing, or nullptr.
const char* resolve(void* handle, Api& api) {
  struct Entry { const char* name; void** slot; };
  const Entry table[] = {
      {"retro_set_environment", (void**)&api.set_environment},
      {"retro_set_video_refresh", (void**)&api.set_video_refresh},
      {"retro_set_audio_sample", (void**)&api.set_audio_sample},
      {"retro_set_audio_sample_batch", (void**)&api.set_audio_sample_batch},
      {"retro_set_input_poll", (void**)&api.set_input_poll},
      {"retro_set_input_state", (void**)&api.set_input_state},
      {"retro_init", (void**)&api.init},
      {"retro_deinit", (void**)&api.deinit},
      {"retro_set_controller_port_device", (void**)&api.set_controller_port_device},
      {"retro_load_game", (void**)&api.load_game},
      {"retro_unload_game", (void**)&api.unload_game},
      {"retro_run", (void**)&api.run},
      {"retro_get_system_av_info", (void**)&api.get_system_av_info},
      {"retro_get_memory_data", (void**)&api.get_memory_data},
      {"retro_get_memory_size", (void**)&api.get_memory_size},
  };
  for (const Entry& e : table) {
    *e.slot = dlsym(handle, e.name);
    if (!*e.slot) return e.name;
  }
  return nullptr;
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
- (double)aspectRatio { return g.aspect; }
- (BOOL)isRunning { return _running; }

- (BOOL)startWithCorePath:(NSString*)corePath
                  romPath:(NSString*)romPath
                systemDir:(NSString*)systemDir
                  saveDir:(NSString*)saveDir
                  options:(NSDictionary<NSString*, NSString*>*)options
                    error:(NSError**)error {
  if (_running) [self stop];

  NSData* romData = [NSData dataWithContentsOfFile:romPath];
  if (!romData.length) {
    if (error) *error = fail(@"The game file could not be read.");
    return NO;
  }

  g.handle = dlopen(corePath.fileSystemRepresentation, RTLD_NOW | RTLD_LOCAL);
  if (!g.handle) {
    const char* why = dlerror();
    if (error) *error = fail([NSString stringWithFormat:@"The emulator core could not be loaded: %s", why ? why : "unknown"]);
    return NO;
  }
  g.api = Api{};
  if (const char* missing = resolve(g.handle, g.api)) {
    dlclose(g.handle);
    g.handle = nullptr;
    if (error) *error = fail([NSString stringWithFormat:@"The emulator core is missing %s.", missing]);
    return NO;
  }

  g.systemDir = systemDir.UTF8String;
  g.saveDir = saveDir.UTF8String;
  g.srmPath = [[saveDir stringByAppendingPathComponent:
                [[romPath.lastPathComponent stringByDeletingPathExtension] stringByAppendingString:@".srm"]]
                UTF8String];
  g.rom.assign(static_cast<const uint8_t*>(romData.bytes),
               static_cast<const uint8_t*>(romData.bytes) + romData.length);
  g.options.clear();
  [options enumerateKeysAndObjectsUsingBlock:^(NSString* k, NSString* v, BOOL*) {
    g.options[k.UTF8String] = v.UTF8String;
  }];
  g.defaults.clear();
  g.pixelFormat = RETRO_PIXEL_FORMAT_RGB565;
  g.pad = 0;
  g.head = 0;
  g.tail = 0;
  g.aspect = 0;
  { std::lock_guard<std::mutex> lock(g.frameLock); g.frame.clear(); g.frameW = g.frameH = 0; }

  g.api.set_environment(onEnvironment);
  g.api.init();
  g.api.set_video_refresh(onVideo);
  g.api.set_audio_sample(onAudioSample);
  g.api.set_audio_sample_batch(onAudioBatch);
  g.api.set_input_poll(onPoll);
  g.api.set_input_state(onInputState);

  retro_game_info game{};
  std::string path = romPath.UTF8String;
  game.path = path.c_str();
  game.data = g.rom.data();
  game.size = g.rom.size();
  if (!g.api.load_game(&game)) {
    g.api.deinit();
    dlclose(g.handle);
    g.handle = nullptr;
    if (error) *error = fail(@"The core refused this game file.");
    return NO;
  }
  g.loaded = true;
  g.api.set_controller_port_device(0, RETRO_DEVICE_JOYPAD);

  retro_system_av_info av{};
  g.api.get_system_av_info(&av);
  if (av.timing.fps > 1) g.fps = av.timing.fps;
  if (av.timing.sample_rate > 1) g.rate = av.timing.sample_rate;
  if (av.geometry.aspect_ratio > 0.1f) {
    g.aspect = av.geometry.aspect_ratio;
  } else if (av.geometry.base_width && av.geometry.base_height) {
    g.aspect = double(av.geometry.base_width) / av.geometry.base_height;
  }

  // Battery RAM from the last session.
  NSData* srm = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:g.srmPath.c_str()]];
  void* ram = g.api.get_memory_data(RETRO_MEMORY_SAVE_RAM);
  size_t ramSize = g.api.get_memory_size(RETRO_MEMORY_SAVE_RAM);
  if (srm && ram && ramSize) std::memcpy(ram, srm.bytes, MIN(ramSize, srm.length));

  _running = YES;
  return YES;
}

- (void)persistSave {
  if (!g.loaded) return;
  void* ram = g.api.get_memory_data(RETRO_MEMORY_SAVE_RAM);
  size_t size = g.api.get_memory_size(RETRO_MEMORY_SAVE_RAM);
  if (!ram || !size) return;
  NSData* data = [NSData dataWithBytes:ram length:size];
  [data writeToFile:[NSString stringWithUTF8String:g.srmPath.c_str()] atomically:YES];
}

- (void)stop {
  if (!_running) return;
  _running = NO;
  [self persistSave];
  if (g.loaded) g.api.unload_game();
  g.loaded = false;
  g.api.deinit();
  if (g.handle) dlclose(g.handle);
  g.handle = nullptr;
}

- (void)runFrame {
  if (_running) g.api.run();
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
