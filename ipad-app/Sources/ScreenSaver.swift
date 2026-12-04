import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

/// Rest screen: after a few minutes without touching the iPad it turns into a dark desk clock
/// (big time, date, render status, music source). It drifts slowly so the old screen doesn't
/// burn in, and dims the backlight. One tap -> back to the buttons.
struct ScreenSaver: View {
    @EnvironmentObject var conn: Connection
    @EnvironmentObject var np: NowPlaying
    /// Called on wake; `true` when the screen was completely dark (asleep).
    let onWake: (Bool) -> Void

    @State private var now = Date()
    @State private var drift = CGSize.zero
    @State private var previousBrightness: CGFloat = 0.6
    @State private var started = Date()
    @State private var asleep = false
    @AppStorage(Appearance.sleepKey) private var sleepMinutes = 10
    @AppStorage(Appearance.allowLockKey) private var allowLock = false
    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    init(onWake: @escaping (Bool) -> Void) {
        self.onWake = onWake
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if !asleep {
            VStack(spacing: 18) {
                Text(time)
                    .font(.system(size: 150, weight: .thin, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(.white.opacity(0.92))
                Text(date)
                    .font(.system(size: 26, weight: .medium))
                    .foregroundColor(.white.opacity(0.55))

                if let job = conn.renders.values.sorted(by: { $0.name < $1.name }).first {
                    VStack(spacing: 8) {
                        HStack(spacing: 8) {
                            Circle().fill(Theme.bad).frame(width: 9, height: 9)
                            Text("Duke renderuar: \(job.name)").lineLimit(1)
                            if let p = job.percent { Text("\(Int(p.rounded()))%").bold() }
                        }
                        .font(.system(size: 18, weight: .semibold))
                        RenderBar(percent: job.percent, height: 6).frame(width: 420)
                        Text([job.eta.map { "mbeten \($0)" }, job.elapsed, job.written].compactMap { $0 }.joined(separator: " · "))
                            .font(.system(size: 14)).foregroundColor(.white.opacity(0.5))
                    }
                    .foregroundColor(.white.opacity(0.85))
                    .padding(.top, 10)
                }

                HStack(spacing: 18) {
                    if np.active && !np.app.isEmpty {
                        Label(np.playing ? "\(np.app) po luan" : "\(np.app) në pauzë",
                              systemImage: np.playing ? "music.note" : "pause.fill")
                    }
                    Label(conn.connected ? "PC i lidhur" : "PC pa lidhje",
                          systemImage: conn.connected ? "cable.connector" : "exclamationmark.triangle")
                }
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(.white.opacity(0.4))
                .padding(.top, 6)

                Text("Prek ekranin për t'u kthyer")
                    .font(.system(size: 12))
                    .foregroundColor(.white.opacity(0.22))
                    .padding(.top, 20)
            }
            .offset(drift)
            .transition(.opacity)
            }
        }
        .contentShape(Rectangle())
        // any touch (tap or swipe) wakes it up immediately
        .gesture(DragGesture(minimumDistance: 0).onEnded { _ in wake() })
        .onAppear {
            previousBrightness = UIScreen.main.brightness
            UIScreen.main.brightness = max(0.08, min(previousBrightness, 0.25))
            started = Date()
        }
        .onDisappear {
            UIScreen.main.brightness = previousBrightness
            UIApplication.shared.isIdleTimerDisabled = true
        }
        // back from the iPad's own lock screen: straight to the buttons
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            if asleep { wake() }
        }
        .onReceive(tick) { t in
            now = t
            // after a while longer, the screen goes completely dark ("off"); a render keeps it on
            if !asleep, sleepMinutes > 0, conn.renders.isEmpty,
               t.timeIntervalSince(started) > Double(sleepMinutes) * 60 {
                withAnimation(.easeInOut(duration: 1.2)) { asleep = true }
                UIScreen.main.brightness = 0
                // let iPadOS switch the screen off by itself (Auto-Lock) to save the battery
                if allowLock { UIApplication.shared.isIdleTimerDisabled = false }
            }
            // move a little every 30 s against burn-in
            if Int(t.timeIntervalSince1970) % 30 == 0 {
                withAnimation(.easeInOut(duration: 3)) {
                    drift = CGSize(width: CGFloat.random(in: -90...90), height: CGFloat.random(in: -50...50))
                }
            }
        }
    }

    private func wake() {
        let wasAsleep = asleep
        UIApplication.shared.isIdleTimerDisabled = true
        UIScreen.main.brightness = previousBrightness
        onWake(wasAsleep)
    }

    private var time: String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: now)
    }

    private var date: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "sq_AL")
        f.dateFormat = "EEEE, d MMMM"
        return f.string(from: now).capitalized
    }
}


/// Notices every touch on the screen without interfering with it: a gesture recognizer on the
/// window that reports touchesBegan and immediately fails, so buttons, scrolling and drags work
/// exactly as before.
final class TouchWatcher: UIGestureRecognizer {
    private static var installed = false
    private var onTouch: (() -> Void)?

    static func install(_ onTouch: @escaping () -> Void) {
        guard !installed else { return }
        DispatchQueue.main.async {
            let window = UIApplication.shared.connectedScenes
                .compactMap { ($0 as? UIWindowScene)?.windows.first(where: { $0.isKeyWindow }) }
                .first ?? UIApplication.shared.windows.first
            guard let w = window else { return }
            let r = TouchWatcher(target: nil, action: nil)
            r.onTouch = onTouch
            r.cancelsTouchesInView = false
            r.delaysTouchesBegan = false
            r.delaysTouchesEnded = false
            w.addGestureRecognizer(r)
            installed = true
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        onTouch?()
        state = .failed
    }

    override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool { false }
    override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool { false }
}
