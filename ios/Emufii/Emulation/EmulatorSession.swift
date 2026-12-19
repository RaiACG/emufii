import AVFoundation
import Foundation
import QuartzCore

/// Runs one game: an emulation thread paced to the core's frame rate, audio from the core's
/// ring buffer, and the latest frame for the display to draw.
@MainActor
final class EmulatorSession: ObservableObject {
    enum Phase: Equatable {
        case idle
        case running
        case failed(String)
    }

    @Published private(set) var phase: Phase = .idle
    /// Width over height the core asked for; known once a game has started.
    @Published private(set) var aspect: Double = 4.0 / 3.0

    private let host = RetroHost.shared
    private var thread: Thread?
    private var audio: AudioOutput?
    private var stopFlag = AtomicBool()

    func start(_ rom: Rom) {
        guard phase != .running else { return }
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let system = docs.appendingPathComponent("System", isDirectory: true)
        let saves = docs.appendingPathComponent("Saves", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: system, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: saves, withIntermediateDirectories: true)
            guard let spec = rom.console.core else {
                phase = .failed("\(rom.console.label) games can't be played on iOS yet.")
                return
            }
            let corePath = Bundle.main.bundlePath + "/Cores/" + spec.dylib
            // Imported from `startWithCorePath:...error:`; Swift sees it as a throwing method.
            try host.start(withCorePath: corePath, romPath: rom.url.path, systemDir: system.path,
                           saveDir: saves.path, options: spec.options)
            aspect = host.aspectRatio > 0 ? host.aspectRatio : 4.0 / 3.0
        } catch {
            phase = .failed(error.localizedDescription)
            return
        }

        let output = AudioOutput(sampleRate: host.sampleRate, host: host)
        output.start()
        audio = output

        let flag = AtomicBool()
        stopFlag = flag
        let host = self.host
        let thread = Thread { Self.loop(host: host, flag: flag) }
        thread.name = "eu.emufii.emulation"
        thread.qualityOfService = .userInteractive
        thread.start()
        self.thread = thread
        phase = .running
    }

    func stop() {
        guard phase == .running else { return }
        stopFlag.store(true)
        // The loop checks the flag every frame; wait for it to leave before the core is torn down.
        while let t = thread, !t.isFinished { Thread.sleep(forTimeInterval: 0.002) }
        thread = nil
        audio?.stop()
        audio = nil
        host.stop()
        phase = .idle
    }

    /// Battery RAM to disk, for when the app is about to be suspended.
    func persist() { host.persistSave() }

    func setPad(_ mask: UInt16) { host.setPad(mask) }

    func currentFrame() -> CGImage? { host.copyFrameImage() }

    private nonisolated static func loop(host: RetroHost, flag: AtomicBool) {
        let frameTime = 1.0 / max(host.framesPerSecond, 1)
        var next = CACurrentMediaTime()
        while !flag.load() {
            host.runFrame()
            next += frameTime
            let now = CACurrentMediaTime()
            if next > now {
                Thread.sleep(forTimeInterval: next - now)
            } else if now - next > frameTime * 5 {
                next = now  // far behind (the app was suspended): do not fast-forward to catch up
            }
        }
    }
}

/// A flag the emulation thread polls. A lock keeps it simple; it is read once per frame.
final class AtomicBool: @unchecked Sendable {
    private var flag = false
    private let lock = NSLock()
    func load() -> Bool { lock.lock(); defer { lock.unlock() }; return flag }
    func store(_ new: Bool) { lock.lock(); flag = new; lock.unlock() }
}
