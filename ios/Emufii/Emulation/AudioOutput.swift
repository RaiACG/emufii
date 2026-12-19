import AVFoundation

/// Plays the core's audio. The core writes into a ring buffer inside `RetroHost`; this pulls from it
/// on the audio thread and pads with silence when the core falls behind.
final class AudioOutput {
    private let engine = AVAudioEngine()
    private var source: AVAudioSourceNode?
    private let sampleRate: Double
    private let host: RetroHost

    init(sampleRate: Double, host: RetroHost) {
        self.sampleRate = sampleRate
        self.host = host
    }

    func start() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [])
        try? AVAudioSession.sharedInstance().setActive(true)

        guard let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: sampleRate,
                                         channels: 2, interleaved: false) else { return }
        let host = self.host
        var scratch = [Int16](repeating: 0, count: 8192 * 2)

        let node = AVAudioSourceNode(format: format) { _, _, frameCount, audioBufferList -> OSStatus in
            let buffers = UnsafeMutableAudioBufferListPointer(audioBufferList)
            let frames = Int(frameCount)
            if scratch.count < frames * 2 { scratch = [Int16](repeating: 0, count: frames * 2) }
            let got = Int(scratch.withUnsafeMutableBufferPointer { host.readAudio($0.baseAddress!, frames: frames) })
            guard buffers.count >= 2,
                  let left = buffers[0].mData?.assumingMemoryBound(to: Float.self),
                  let right = buffers[1].mData?.assumingMemoryBound(to: Float.self) else { return noErr }
            let scale: Float = 1.0 / 32768.0
            for i in 0..<frames {
                if i < got {
                    left[i] = Float(scratch[i * 2]) * scale
                    right[i] = Float(scratch[i * 2 + 1]) * scale
                } else {
                    left[i] = 0
                    right[i] = 0
                }
            }
            return noErr
        }
        source = node
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        try? engine.start()
    }

    func stop() {
        engine.stop()
        if let source { engine.detach(source) }
        source = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
