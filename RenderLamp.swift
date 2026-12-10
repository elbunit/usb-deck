import SwiftUI
import UIKit

/// The iPad as a "render lamp": while the PC renders, the whole screen is a liquid of colour that
/// slowly fills from the bottom up – visible from across the room. Done: it glows green.
/// Failed: it pulses red. A tap closes it.
struct RenderLamp: View {
    @EnvironmentObject var conn: Connection
    let onClose: () -> Void

    @AppStorage("usbdeck.renderLamp.auto") private var auto = true
    @State private var previousBrightness: CGFloat = 0.7
    @State private var started = Date()
    @State private var shownLevel: CGFloat = 0
    @State private var result: RenderEvent?       // the end of the render this lamp was watching

    private enum Mode { case running, done, failed, idle }

    private var jobs: [RenderEvent] { conn.renders.values.sorted { $0.name < $1.name } }

    private var mode: Mode {
        if !jobs.isEmpty { return .running }
        if let r = result { return r.state == "failed" ? .failed : .done }
        return .idle
    }

    /// 0…1 – the average of all running renders (unknown % = a slow "breathing" level)
    private var level: CGFloat? {
        let known = jobs.compactMap { $0.percent }
        guard !known.isEmpty else { return nil }
        return CGFloat(known.reduce(0, +) / Double(known.count) / 100)
    }

    private var colors: [Color] {
        switch mode {
        case .done: return [Color(red: 0.12, green: 0.85, blue: 0.45), Color(red: 0.05, green: 0.6, blue: 0.4)]
        case .failed: return [Color(red: 1, green: 0.25, blue: 0.25), Color(red: 0.7, green: 0.05, blue: 0.15)]
        default: return [Color(red: 0.32, green: 0.55, blue: 1), Color(red: 0.56, green: 0.33, blue: 1)]
        }
    }

    var body: some View {
        TimelineView(.animation) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            ZStack {
                Color.black.ignoresSafeArea()
                liquid(t)
                labels(t)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { onClose() }
        .onAppear {
            previousBrightness = UIScreen.main.brightness
            UIScreen.main.brightness = 1
            started = Date()
            if jobs.isEmpty, let d = conn.renderDone { result = d; shownLevel = 1 }
            updateLevel()
        }
        .onDisappear { UIScreen.main.brightness = previousBrightness }
        .onChange(of: level) { _ in updateLevel() }
        .onChange(of: conn.renderDone?.id) { _ in
            if let d = conn.renderDone, d.state == "done" || d.state == "failed" {
                result = d
                withAnimation(.easeInOut(duration: 1.2)) { shownLevel = 1 }
            }
        }
        .onChange(of: jobs.count) { n in
            if n > 0 { result = nil; updateLevel() }        // a new render started
        }
        .statusBar(hidden: true)
    }

    private func updateLevel() {
        guard mode == .running else { return }
        withAnimation(.easeInOut(duration: 1.5)) { shownLevel = max(0.03, level ?? 0.35) }
    }

    // MARK: the liquid

    @ViewBuilder private func liquid(_ t: Double) -> some View {
        let pulse = mode == .failed ? (0.55 + 0.45 * (0.5 + 0.5 * sin(t * 7))) : 1
        let breathe: CGFloat = (mode == .running && level == nil) ? CGFloat(0.05 * sin(t / 1.6)) : 0
        let fill = mode == .idle ? 0.06 : min(1, max(0, shownLevel + breathe))
        let amp: CGFloat = mode == .running ? 16 : 7
        GeometryReader { geo in
            ZStack {
                // glow around the surface
                LinearGradient(colors: [colors[0].opacity(0.0), colors[0].opacity(0.35)],
                               startPoint: .top, endPoint: .bottom)
                    .opacity(mode == .done ? 0.6 + 0.4 * sin(t * 2.2) : 0.5)
                // back wave
                LiquidShape(level: fill, phase: CGFloat(t * 1.3) + 2, amp: amp * 0.8, waves: 1.2)
                    .fill(colors[1].opacity(0.55))
                // front wave
                LiquidShape(level: fill, phase: CGFloat(t * 2.1), amp: amp, waves: 1.7)
                    .fill(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
                bubbles(t, size: geo.size, fill: fill)
            }
            .opacity(pulse)
        }
        .ignoresSafeArea()
    }

    private func bubbles(_ t: Double, size: CGSize, fill: CGFloat) -> some View {
        let surface = size.height * (1 - fill)
        return ZStack {
            ForEach(0..<14, id: \.self) { i in
                let speed = 40 + Double(i % 5) * 14
                let span = max(Double(size.height - surface), 1)
                let y = Double(size.height) - (t * speed + Double(i) * 97).truncatingRemainder(dividingBy: span)
                let x = (Double(i) * 0.137 + 0.05).truncatingRemainder(dividingBy: 1) * Double(size.width)
                    + 14 * sin(t * 1.4 + Double(i))
                Circle()
                    .fill(Color.white.opacity(0.18))
                    .frame(width: CGFloat(5 + i % 4 * 3), height: CGFloat(5 + i % 4 * 3))
                    .position(x: x, y: y)
            }
        }
        .opacity(fill > 0.08 && mode != .failed ? 1 : 0)
    }

    // MARK: text

    @ViewBuilder private func labels(_ t: Double) -> some View {
        VStack(spacing: 10) {
            switch mode {
            case .running:
                Text(level.map { "\(Int(($0 * 100).rounded()))%" } ?? "Render…")
                    .font(.system(size: 170, weight: .thin, design: .rounded))
                    .monospacedDigit()
                Text(jobs.count > 1 ? "\(jobs.count) render-a" : (jobs.first?.name ?? ""))
                    .font(.system(size: 26, weight: .semibold)).lineLimit(1)
                if let eta = jobs.first?.eta, !eta.isEmpty {
                    Text("edhe \(eta)").font(.system(size: 22, weight: .medium)).opacity(0.8)
                }
            case .done:
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 130, weight: .bold))
                    .scaleEffect(1 + 0.04 * sin(t * 2.2))
                Text("GATI").font(.system(size: 80, weight: .black, design: .rounded))
                Text(result?.name ?? "").font(.system(size: 24, weight: .semibold)).lineLimit(1)
                Text("Prek për dorëzim").font(.system(size: 18, weight: .medium)).opacity(0.75)
            case .failed:
                Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 120, weight: .bold))
                Text("DËSHTOI").font(.system(size: 80, weight: .black, design: .rounded))
                Text(result?.reason ?? result?.name ?? "").font(.system(size: 22, weight: .semibold))
                    .lineLimit(2).multilineTextAlignment(.center)
            case .idle:
                Image(systemName: "lightbulb.fill").font(.system(size: 70)).opacity(0.7)
                Text("Llamba e render-it").font(.system(size: 34, weight: .bold, design: .rounded))
                Text("Asnjë render tani. Kur nis një render në PC, ekrani mbushet me ngjyrë.")
                    .font(.system(size: 18)).opacity(0.7)
                Toggle("Ndize vetë kur iPad-i pushon gjatë një render-i", isOn: $auto)
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: 520)
                    .padding(.top, 20)
            }
        }
        .foregroundColor(.white)
        .shadow(color: .black.opacity(0.35), radius: 12)
        .padding(.horizontal, 40)
    }
}

/// A filled area from the bottom up to `level`, with a sine wave on top.
struct LiquidShape: Shape {
    var level: CGFloat          // 0…1
    var phase: CGFloat
    var amp: CGFloat
    var waves: CGFloat

    var animatableData: CGFloat {
        get { level }
        set { level = newValue }
    }

    func path(in r: CGRect) -> Path {
        var p = Path()
        let y0 = r.height * (1 - level)
        let a = level >= 0.999 ? 0 : amp
        p.move(to: CGPoint(x: 0, y: r.height))
        p.addLine(to: CGPoint(x: 0, y: y0 + sin(phase) * a))
        var x: CGFloat = 0
        while x <= r.width {
            let y = y0 + sin(x / max(r.width, 1) * .pi * 2 * waves + phase) * a
            p.addLine(to: CGPoint(x: x, y: y))
            x += 8
        }
        p.addLine(to: CGPoint(x: r.width, y: y0 + sin(.pi * 2 * waves + phase) * a))
        p.addLine(to: CGPoint(x: r.width, y: r.height))
        p.closeSubpath()
        return p
    }
}
