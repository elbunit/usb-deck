import SwiftUI

/// Turns the card over around the vertical axis (profile switch).
struct FlipEffect: ViewModifier {
    let angle: Double
    let fade: Double

    func body(content: Content) -> some View {
        content
            .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), perspective: 0.55)
            .opacity(fade)
    }
}

/// Live content inside a button: clock, Premiere timecode, PC volume, render %, mic, time worked today,
/// current project. Shown instead of the icon; the button still does its normal action when pressed.
struct LiveButtonContent: View {
    @EnvironmentObject var conn: Connection
    @EnvironmentObject var pp: PremiereModel
    let kind: String
    let side: CGFloat
    let wide: Bool
    let accent: Color

    @State private var now = Date()
    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        Group {
            switch kind {
            case "clock":
                big(clockText, small: dateText)
            case "timecode":
                big(pp.connected ? pp.timecode(pp.seconds) : "--:--:--:--",
                    small: pp.sequence?.name ?? "Premiere", mono: true)
            case "volume":
                volume
            case "render":
                render
            case "mic":
                let muted = conn.mixer?.mic?.muted ?? false
                VStack(spacing: 4) {
                    Image(systemName: muted ? "mic.slash.fill" : "mic.fill")
                        .font(.system(size: side * 0.3, weight: .bold))
                        .foregroundColor(muted ? Theme.bad : Color(red: 0.3, green: 1, blue: 0.55))
                        .shadow(color: muted ? Theme.bad.opacity(0.7) : Color.green.opacity(0.6), radius: 8)
                    Text(muted ? "MUTE" : "LIVE")
                        .font(.system(size: side * 0.11, weight: .heavy, design: .rounded))
                }
            case "today":
                let today = conn.timeSummary?.range == "today" ? conn.timeSummary?.total : nil
                big(today.map(duration) ?? "–", small: "punë sot")
                    .onAppear { conn.requestTime("today") }
            case "project":
                let name = conn.timeSummary?.current?.project ?? (pp.project.isEmpty ? "–" : pp.project)
                VStack(spacing: 3) {
                    Image(systemName: "folder.fill").font(.system(size: side * 0.16, weight: .bold)).opacity(0.8)
                    Text(name)
                        .font(.system(size: side * 0.1, weight: .bold, design: .rounded))
                        .multilineTextAlignment(.center)
                        .lineLimit(wide ? 2 : 3)
                        .minimumScaleFactor(0.5)
                }
            default:
                EmptyView()
            }
        }
        .foregroundColor(.white)
        .onReceive(tick) { t in
            if kind == "clock" { now = t }
            if kind == "today" && Int(t.timeIntervalSince1970) % 60 == 0 { conn.requestTime("today") }
            // a live timecode on screen: ask Premiere for the playhead more often
            if kind == "timecode" && Int(t.timeIntervalSince1970) % 3 == 0 { conn.send(["type": "ppro_fast"]) }
        }
    }

    private func big(_ value: String, small: String, mono: Bool = false) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(size: side * (wide ? 0.24 : 0.2), weight: .heavy, design: mono ? .monospaced : .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.4)
            Text(small)
                .font(.system(size: side * 0.085, weight: .semibold))
                .opacity(0.7)
                .lineLimit(1)
        }
    }

    private var volume: some View {
        let v = conn.mixer?.master?.volume ?? 0
        let muted = conn.mixer?.master?.muted ?? false
        return VStack(spacing: side * 0.06) {
            HStack(spacing: 4) {
                Image(systemName: muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                Text("\(Int((v * 100).rounded()))%").monospacedDigit()
            }
            .font(.system(size: side * 0.14, weight: .heavy, design: .rounded))
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.black.opacity(0.35))
                    Capsule().fill(muted ? Color.gray : Color.white)
                        .frame(width: g.size.width * CGFloat(max(0, min(v, 1))))
                        .shadow(color: .white.opacity(0.6), radius: 4)
                }
            }
            .frame(height: max(6, side * 0.07))
            .padding(.horizontal, side * 0.1)
        }
        .animation(.easeOut(duration: 0.2), value: v)
    }

    private var render: some View {
        let job = conn.renders.values.first
        let pct = job?.percent ?? 0
        return ZStack {
            Circle().stroke(Color.black.opacity(0.3), lineWidth: side * 0.06)
            Circle()
                .trim(from: 0, to: CGFloat(job == nil ? 0 : max(0.02, pct / 100)))
                .stroke(Color.white, style: StrokeStyle(lineWidth: side * 0.06, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: .white.opacity(0.6), radius: 5)
            VStack(spacing: 0) {
                Text(job == nil ? "–" : "\(Int(pct))%")
                    .font(.system(size: side * 0.15, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                Text(job?.eta ?? (job == nil ? "pa render" : "render"))
                    .font(.system(size: side * 0.07, weight: .semibold))
                    .opacity(0.7)
                    .lineLimit(1)
            }
        }
        .frame(width: side * 0.56, height: side * 0.56)
        .animation(.easeOut(duration: 0.4), value: pct)
    }

    private var clockText: String {
        let f = DateFormatter(); f.dateFormat = "HH:mm"; return f.string(from: now)
    }

    private var dateText: String {
        let f = DateFormatter(); f.locale = Locale(identifier: "sq_AL"); f.dateFormat = "EEE d MMM"
        return f.string(from: now)
    }

    private func duration(_ s: Int) -> String {
        let h = s / 3600, m = (s % 3600) / 60
        return h > 0 ? "\(h)h \(m)m" : "\(m)m"
    }
}
