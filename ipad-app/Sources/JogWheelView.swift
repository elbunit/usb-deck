import SwiftUI
import UIKit
import AVFoundation

/// Rotary jog wheel. Every `stepDegrees` of rotation emits one step (+1 clockwise, -1 counter-clockwise).
/// Each step "clicks": a short mechanical tick sound, a haptic tap (on devices that have a Taptic Engine),
/// the dial snaps notch by notch and the rim flashes in the turning direction.
struct JogWheelView: View {
    var stepDegrees: Double = 12
    var label: String = ""
    let onStep: (Int) -> Void

    @AppStorage("jogClickSound") private var clickSound = true
    @AppStorage("jogClickVolume") private var clickVolume = 0.6

    @State private var lastAngle: Double?
    @State private var accumulated: Double = 0
    @State private var notches: Int = 0          // dial position in whole steps (ratchet feel)
    @State private var touching = false
    @State private var sessionSteps = 0          // shown in the middle while turning
    @State private var flashDir = 0              // -1 / +1 rim flash
    @State private var flashToken = 0
    @State private var bump = false

    init(stepDegrees: Double = 12, label: String = "", onStep: @escaping (Int) -> Void) {
        self.stepDegrees = stepDegrees
        self.label = label
        self.onStep = onStep
    }

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)

            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [Color(white: 0.22), Color(white: 0.10)],
                                         center: .center, startRadius: 0, endRadius: size / 2))
                Circle()
                    .strokeBorder(touching ? Theme.accent.opacity(0.8) : Color.white.opacity(0.08), lineWidth: 2)

                // Direction flash on the rim: a short arc that lights up on every step.
                Circle()
                    .trim(from: 0, to: 0.22)
                    .stroke(Theme.accent, style: StrokeStyle(lineWidth: size * 0.025, lineCap: .round))
                    .frame(width: size * 0.95, height: size * 0.95)
                    .rotationEffect(.degrees(flashDir >= 0 ? -90 : -90 - 0.22 * 360))
                    .opacity(flashDir == 0 ? 0 : 0.9)
                    .shadow(color: Theme.accent.opacity(0.8), radius: 8)
                    .animation(.easeOut(duration: 0.25), value: flashToken)

                ZStack {
                    ForEach(0..<48, id: \.self) { i in
                        Capsule()
                            .fill(Color.white.opacity(i % 4 == 0 ? 0.55 : 0.18))
                            .frame(width: 2, height: i % 4 == 0 ? size * 0.05 : size * 0.025)
                            .offset(y: -size / 2 + size * 0.06)
                            .rotationEffect(.degrees(Double(i) * 7.5))
                    }
                    Circle()
                        .fill(touching ? Theme.accent : Color.white.opacity(0.85))
                        .frame(width: size * 0.07, height: size * 0.07)
                        .offset(y: -size / 2 + size * 0.17)
                        .shadow(color: touching ? Theme.accent : .clear, radius: 6)
                }
                // Snaps from notch to notch instead of gliding: feels like a ratchet.
                .rotationEffect(.degrees(Double(notches) * stepDegrees))
                .animation(.interactiveSpring(response: 0.12, dampingFraction: 0.55), value: notches)

                Circle()
                    .fill(Color(white: 0.07))
                    .frame(width: size * 0.32, height: size * 0.32)
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.06), lineWidth: 1))
                    .overlay(
                        VStack(spacing: 2) {
                            if touching && sessionSteps != 0 {
                                Text(sessionSteps > 0 ? "+\(sessionSteps)" : "\(sessionSteps)")
                                    .font(.system(size: size * 0.075, weight: .bold, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundColor(.white)
                            }
                            if !label.isEmpty {
                                Text(label)
                                    .font(.system(size: size * 0.04, weight: .semibold))
                                    .foregroundColor(.white.opacity(0.5))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.6)
                            }
                        }
                        .padding(6)
                    )
                    .scaleEffect(bump ? 0.94 : 1)
                    .animation(.spring(response: 0.15, dampingFraction: 0.5), value: bump)
            }
            .frame(width: size, height: size)
            .position(center)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        if !touching {
                            touching = true
                            sessionSteps = 0
                            JogFeedback.shared.prepare()
                        }
                        let dx = Double(value.location.x - center.x)
                        let dy = Double(value.location.y - center.y)
                        // Ignore the dead zone in the middle – angle is unstable there.
                        guard (dx * dx + dy * dy).squareRoot() > Double(size) * 0.12 else {
                            lastAngle = nil
                            return
                        }
                        let angle = atan2(dy, dx) * 180 / Double.pi
                        if let last = lastAngle {
                            var delta = angle - last
                            if delta > 180 { delta -= 360 }
                            if delta < -180 { delta += 360 }
                            accumulated += delta
                            var steps = 0
                            while accumulated >= stepDegrees { accumulated -= stepDegrees; steps += 1 }
                            while accumulated <= -stepDegrees { accumulated += stepDegrees; steps -= 1 }
                            if steps != 0 { step(steps) }
                        }
                        lastAngle = angle
                    }
                    .onEnded { _ in
                        touching = false
                        lastAngle = nil
                        accumulated = 0
                        flashDir = 0
                        flashToken += 1
                    }
            )
        }
    }

    private func step(_ steps: Int) {
        notches += steps
        sessionSteps += steps
        flashDir = steps > 0 ? 1 : -1
        flashToken += 1
        bump.toggle()
        JogFeedback.shared.tick(sound: clickSound, volume: Float(clickVolume), up: steps > 0)
        onStep(steps)
    }
}

/// Click sound + haptic for the jog wheel. The tick is synthesized once (no audio files);
/// a small pool of players lets fast spins click without cutting each other off.
final class JogFeedback {
    static let shared = JogFeedback()

    private let haptic = UIImpactFeedbackGenerator(style: .rigid)
    private var players: [AVAudioPlayer] = []
    private var playersUp: [AVAudioPlayer] = []
    private var next = 0
    private var lastTick = Date.distantPast
    private var sessionReady = false

    private init() {
        let down = Self.makeTick(freq: 2600)
        let up = Self.makeTick(freq: 3100)
        for _ in 0..<5 {
            if let p = try? AVAudioPlayer(data: down) { p.prepareToPlay(); players.append(p) }
            if let p = try? AVAudioPlayer(data: up) { p.prepareToPlay(); playersUp.append(p) }
        }
    }

    func prepare() {
        haptic.prepare()
        if !sessionReady {
            try? AVAudioSession.sharedInstance().setCategory(.playback, options: [.mixWithOthers])
            try? AVAudioSession.sharedInstance().setActive(true)
            sessionReady = true
        }
    }

    func tick(sound: Bool, volume: Float, up: Bool) {
        // Very fast spins: max ~45 clicks per second, otherwise it turns into a buzz.
        let now = Date()
        guard now.timeIntervalSince(lastTick) > 0.022 else { return }
        lastTick = now

        haptic.impactOccurred(intensity: 0.8)
        haptic.prepare()

        guard sound else { return }
        let pool = up ? playersUp : players
        guard !pool.isEmpty else { return }
        let p = pool[next % pool.count]
        next += 1
        p.volume = max(0, min(volume, 1))
        p.currentTime = 0
        p.play()
    }

    /// A 12 ms mechanical "tick": a noise transient plus a damped high tone.
    private static func makeTick(freq: Double) -> Data {
        let rate = 44100.0
        let n = Int(rate * 0.012)
        var samples = [Int16](repeating: 0, count: n)
        var seed: UInt32 = 12345
        for i in 0..<n {
            let t = Double(i) / rate
            seed = seed &* 1664525 &+ 1013904223
            let noise = Double(Int32(bitPattern: seed)) / Double(Int32.max)
            let v = noise * exp(-t * 900) * 0.55 + sin(2 * .pi * freq * t) * exp(-t * 420) * 0.6
            samples[i] = Int16(max(-1, min(1, v)) * 30000)
        }
        var data = Data()
        func u32(_ v: UInt32) { var x = v.littleEndian; data.append(Data(bytes: &x, count: 4)) }
        func u16(_ v: UInt16) { var x = v.littleEndian; data.append(Data(bytes: &x, count: 2)) }
        let bytes = UInt32(n * 2)
        data.append("RIFF".data(using: .ascii)!); u32(36 + bytes)
        data.append("WAVE".data(using: .ascii)!)
        data.append("fmt ".data(using: .ascii)!); u32(16); u16(1); u16(1)
        u32(UInt32(rate)); u32(UInt32(rate) * 2); u16(2); u16(16)
        data.append("data".data(using: .ascii)!); u32(bytes)
        samples.withUnsafeBufferPointer { data.append(Data(buffer: $0)) }
        return data
    }
}
