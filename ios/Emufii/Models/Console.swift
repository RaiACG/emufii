import SwiftUI

/// Which buttons the on-screen controller shows.
enum PadLayout {
    case nes, handheld  // d-pad, A, B, Select, Start
    case gba            // the above plus L and R
    case snes           // the above plus X, Y, L and R

    var hasShoulders: Bool { self == .gba || self == .snes }
    var hasXY: Bool { self == .snes }
}

struct CoreSpec {
    let dylib: String
    let options: [String: String]
    let layout: PadLayout
}

/// Port of the Android `Console` enum (app-android/.../library/Console.kt). Only consoles with a
/// known file extension are listed so far; `playableOnIOS` marks the ones this app can run.
enum Console: String, CaseIterable, Identifiable, Codable {
    case nes, snes, n64
    case gb, gbc, gba
    case ds, threeDS
    case gamecube, wii
    case psp

    var id: String { rawValue }

    var label: String {
        switch self {
        case .nes: return "NES"
        case .snes: return "Super Nintendo"
        case .n64: return "Nintendo 64"
        case .gb: return "Game Boy"
        case .gbc: return "Game Boy Color"
        case .gba: return "Game Boy Advance"
        case .ds: return "DS"
        case .threeDS: return "3DS"
        case .gamecube: return "GameCube"
        case .wii: return "Wii"
        case .psp: return "PSP"
        }
    }

    /// Same extension sets as Android. Extensions two consoles share are left out here.
    var extensions: Set<String> {
        switch self {
        case .nes: return ["nes"]
        case .snes: return ["sfc", "smc"]
        case .n64: return ["z64", "n64", "v64"]
        case .gb: return ["gb"]
        case .gbc: return ["gbc"]
        case .gba: return ["gba"]
        case .ds: return ["nds", "dsi", "ids", "srl"]
        case .threeDS: return ["3ds", "cci", "cxi", "cia", "3dsx"]
        case .gamecube: return ["gcm"]
        case .wii: return ["rvz", "wia", "wbfs"]
        case .psp: return ["cso", "pbp"]
        }
    }

    /// The libretro core that runs this console, or nil when none is built for iOS yet. Each core
    /// is a dylib in the app's Cores folder, made by Cores/build-cores.sh.
    var core: CoreSpec? {
        switch self {
        case .nes:
            return CoreSpec(dylib: "fceumm_libretro.dylib", options: [:], layout: .nes)
        case .snes:
            // The option set the Android build pins (SnesCore::supafaustOptions, one player).
            return CoreSpec(dylib: "supafaust_libretro.dylib", options: [
                "supafaust_region": "auto",
                "supafaust_frame_begin_vblank": "enabled",
                "supafaust_run_ahead": "disabled",
                "supafaust_multitap": "disabled",
                "supafaust_cx4_clock_rate": "100",
                "supafaust_superfx_clock_rate": "100",
                "supafaust_superfx_icache": "disabled",
                "supafaust_audio_rate": "disabled",
                "supafaust_pixel_format": "rgb565",
                "supafaust_h_filter": "phr256blend_auto512",
                "supafaust_deinterlacer": "bob_offset",
                "supafaust_correct_aspect": "enabled",
                "supafaust_slstart": "0",
                "supafaust_slend": "223",
                "supafaust_slstartp": "0",
                "supafaust_slendp": "238",
                "supafaust_thread_affinity_emu": "0x0",
                "supafaust_thread_affinity_ppu": "0x0",
                "supafaust_renderer": "st",
            ], layout: .snes)
        case .gb, .gbc:
            return CoreSpec(dylib: "gambatte_libretro.dylib", options: [:], layout: .handheld)
        case .gba:
            return CoreSpec(dylib: "mgba_libretro.dylib", options: [:], layout: .gba)
        default:
            return nil
        }
    }

    var playableOnIOS: Bool { core != nil }

    var tint: Color {
        switch self {
        case .nes: return Color(red: 0.78, green: 0.22, blue: 0.22)
        case .snes: return Color(red: 0.45, green: 0.38, blue: 0.75)
        case .n64: return Color(red: 0.20, green: 0.55, blue: 0.40)
        case .gb, .gbc, .gba: return Color(red: 0.40, green: 0.50, blue: 0.30)
        case .ds, .threeDS: return Color(red: 0.25, green: 0.50, blue: 0.80)
        case .gamecube: return Color(red: 0.45, green: 0.30, blue: 0.70)
        case .wii: return Color(red: 0.30, green: 0.65, blue: 0.85)
        case .psp: return Color(red: 0.20, green: 0.25, blue: 0.40)
        }
    }

    static func forExtension(_ ext: String) -> Console? {
        let e = ext.lowercased()
        return allCases.first { $0.extensions.contains(e) }
    }

    /// The name the coordinator uses in its session list (`console`), matched loosely.
    static func fromCoordinator(_ name: String?) -> Console? {
        guard let name = name?.lowercased() else { return nil }
        return allCases.first { $0.rawValue == name || $0.label.lowercased() == name }
    }
}
