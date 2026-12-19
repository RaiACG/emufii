import SwiftUI
import UIKit

/// Full-screen player: the game picture plus an on-screen controller that matches the console.
struct PlayerView: View {
    @EnvironmentObject private var session: EmulatorSession
    @Environment(\.dismiss) private var dismiss
    @AppStorage("display.smooth") private var smooth = false
    @AppStorage("controls.haptics") private var haptics = true

    let rom: Rom
    @State private var held: UInt16 = 0

    private var layout: PadLayout { rom.console.core?.layout ?? .snes }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            switch session.phase {
            case .failed(let message):
                VStack(spacing: 16) {
                    Text("Couldn't start \(rom.displayName)").font(.headline).foregroundStyle(.white)
                    Text(message).foregroundStyle(.white.opacity(0.7)).multilineTextAlignment(.center)
                    Button("Close") { dismiss() }.buttonStyle(.borderedProminent)
                }
                .padding()
            default:
                GeometryReader { geo in
                    if geo.size.width > geo.size.height {
                        HStack(spacing: 0) {
                            ControllerLeft(held: $held, haptics: haptics, layout: layout)
                                .frame(width: geo.size.width * 0.24)
                            FrameView(session: session, smooth: smooth)
                                .aspectRatio(session.aspect, contentMode: .fit)
                                .frame(maxWidth: .infinity)
                            ControllerRight(held: $held, haptics: haptics, layout: layout)
                                .frame(width: geo.size.width * 0.24)
                        }
                    } else {
                        VStack(spacing: 0) {
                            FrameView(session: session, smooth: smooth)
                                .aspectRatio(session.aspect, contentMode: .fit)
                            HStack {
                                ControllerLeft(held: $held, haptics: haptics, layout: layout)
                                ControllerRight(held: $held, haptics: haptics, layout: layout)
                            }
                            .frame(maxHeight: .infinity)
                        }
                    }
                }
            }

            VStack {
                HStack {
                    Button { close() } label: {
                        Image(systemName: "xmark.circle.fill").font(.title2).foregroundStyle(.white.opacity(0.7))
                    }
                    Spacer()
                }
                .padding()
                Spacer()
            }
        }
        .statusBarHidden(true)
        .onAppear { session.start(rom) }
        .onDisappear { session.stop() }
        .onChange(of: held) { session.setPad($0) }
    }

    private func close() {
        session.stop()
        dismiss()
    }
}

/// Draws the latest frame once per display refresh, using nearest-neighbour unless smoothing is on.
private struct FrameView: UIViewRepresentable {
    let session: EmulatorSession
    let smooth: Bool

    func makeUIView(context: Context) -> FrameUIView {
        let view = FrameUIView()
        view.session = session
        return view
    }

    func updateUIView(_ view: FrameUIView, context: Context) {
        view.layer.magnificationFilter = smooth ? .linear : .nearest
    }
}

private final class FrameUIView: UIView {
    var session: EmulatorSession?
    private var link: CADisplayLink?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .black
        layer.contentsGravity = .resizeAspect
        layer.magnificationFilter = .nearest
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        link?.invalidate()
        link = nil
        guard window != nil else { return }
        let link = CADisplayLink(target: self, selector: #selector(tick))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    @objc private func tick() {
        guard let image = session?.currentFrame() else { return }
        layer.contents = image
    }
}

// MARK: - Controller

/// Button bits, the same layout as RETRO_DEVICE_ID_JOYPAD in libretro.h.
private enum Pad {
    static let b: UInt16 = 1 << 0, y: UInt16 = 1 << 1, select: UInt16 = 1 << 2, start: UInt16 = 1 << 3
    static let up: UInt16 = 1 << 4, down: UInt16 = 1 << 5, left: UInt16 = 1 << 6, right: UInt16 = 1 << 7
    static let a: UInt16 = 1 << 8, x: UInt16 = 1 << 9, l: UInt16 = 1 << 10, r: UInt16 = 1 << 11
}

private func haptic(_ on: Bool) {
    guard on else { return }
    UIImpactFeedbackGenerator(style: .light).impactOccurred()
}

/// One button that is held while a finger is on it. Each has its own gesture, so several can be held at once.
private struct PadButton: View {
    let title: String
    let bit: UInt16
    @Binding var held: UInt16
    let haptics: Bool
    var diameter: CGFloat = 46

    var body: some View {
        let down = held & bit != 0
        Text(title)
            .font(.system(size: diameter * 0.34, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .frame(width: diameter, height: diameter)
            .background(Circle().fill(Color.white.opacity(down ? 0.45 : 0.18)))
            .overlay(Circle().stroke(Color.white.opacity(0.35), lineWidth: 1))
            .contentShape(Circle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    if held & bit == 0 {
                        held |= bit
                        haptic(haptics)
                    }
                }
                .onEnded { _ in held &= ~bit })
    }
}

private struct Gap: View {
    var body: some View { Color.clear.frame(width: 46, height: 46) }
}

private struct ControllerLeft: View {
    @Binding var held: UInt16
    let haptics: Bool
    let layout: PadLayout

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                if layout.hasShoulders {
                    PadButton(title: "L", bit: Pad.l, held: $held, haptics: haptics)
                }
                Spacer()
            }
            Spacer(minLength: 0)
            Grid(horizontalSpacing: 4, verticalSpacing: 4) {
                GridRow { Gap(); PadButton(title: "▲", bit: Pad.up, held: $held, haptics: haptics); Gap() }
                GridRow {
                    PadButton(title: "◀", bit: Pad.left, held: $held, haptics: haptics)
                    Gap()
                    PadButton(title: "▶", bit: Pad.right, held: $held, haptics: haptics)
                }
                GridRow { Gap(); PadButton(title: "▼", bit: Pad.down, held: $held, haptics: haptics); Gap() }
            }
            Spacer(minLength: 0)
            HStack {
                PadButton(title: "Sel", bit: Pad.select, held: $held, haptics: haptics, diameter: 40)
                Spacer()
            }
        }
        .padding(12)
    }
}

private struct ControllerRight: View {
    @Binding var held: UInt16
    let haptics: Bool
    let layout: PadLayout

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Spacer()
                if layout.hasShoulders {
                    PadButton(title: "R", bit: Pad.r, held: $held, haptics: haptics)
                }
            }
            Spacer(minLength: 0)
            if layout.hasXY {
                // SNES diamond: X top, Y left, A right, B bottom.
                Grid(horizontalSpacing: 4, verticalSpacing: 4) {
                    GridRow { Gap(); PadButton(title: "X", bit: Pad.x, held: $held, haptics: haptics); Gap() }
                    GridRow {
                        PadButton(title: "Y", bit: Pad.y, held: $held, haptics: haptics)
                        Gap()
                        PadButton(title: "A", bit: Pad.a, held: $held, haptics: haptics)
                    }
                    GridRow { Gap(); PadButton(title: "B", bit: Pad.b, held: $held, haptics: haptics); Gap() }
                }
            } else {
                // NES, Game Boy and Game Boy Advance: B on the left, A on the right.
                HStack(spacing: 8) {
                    PadButton(title: "B", bit: Pad.b, held: $held, haptics: haptics, diameter: 56)
                    PadButton(title: "A", bit: Pad.a, held: $held, haptics: haptics, diameter: 56)
                        .offset(y: -18)
                }
            }
            Spacer(minLength: 0)
            HStack {
                Spacer()
                PadButton(title: "Start", bit: Pad.start, held: $held, haptics: haptics, diameter: 40)
            }
        }
        .padding(12)
    }
}
