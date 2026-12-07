import SwiftUI

/// One pad on the grid. Sends "down" on touch and "up" on release so the
/// PC agent can do tap, hold (key held down) and auto-repeat.
struct DeckButtonView: View {
    let button: DeckButton?
    let fallbackColor: Color
    let ack: ButtonAck?
    let onDown: () -> Void
    let onUp: () -> Void

    @State private var pressed = false
    @State private var flash: Color?
    @State private var flashLabel = ""
    @State private var shake: CGFloat = 0
    @State private var iconPhase = false
    @AppStorage(Appearance.iconAnimKey) private var iconAnim = true
    @AppStorage(Appearance.tiltKey) private var tiltOn = true
    @State private var touch: CGPoint?          // finger position (0...1) while held: 3D tilt + light

    init(button: DeckButton?, fallbackColor: Color, ack: ButtonAck? = nil,
         onDown: @escaping () -> Void, onUp: @escaping () -> Void) {
        self.button = button
        self.fallbackColor = fallbackColor
        self.ack = ack
        self.onDown = onDown
        self.onUp = onUp
    }

    /// Colour + short name of the program a press went to.
    static func appStyle(_ exe: String) -> (Color, String) {
        let e = exe.lowercased()
        if e.hasPrefix("adobe premiere") { return (Color(red: 0.6, green: 0.55, blue: 1.0), "Premiere") }
        if e.hasPrefix("afterfx") { return (Color(red: 0.82, green: 0.57, blue: 1.0), "After Effects") }
        if e.hasPrefix("photoshop") { return (Color(red: 0.19, green: 0.66, blue: 1.0), "Photoshop") }
        if e.hasPrefix("resolve") { return (Color(red: 1.0, green: 0.55, blue: 0.1), "DaVinci") }
        if e.hasPrefix("adobe media encoder") { return (Color(red: 0.2, green: 0.8, blue: 0.55), "Media Encoder") }
        if e.hasPrefix("illustrator") { return (Color(red: 1.0, green: 0.6, blue: 0.0), "Illustrator") }
        if e == "pc" || e.isEmpty { return (Color.white, "PC") }
        let name = e.replacingOccurrences(of: ".exe", with: "")
        return (Color.white, name.prefix(1).uppercased() + name.dropFirst())
    }

    @EnvironmentObject var conn: Connection
    @ObservedObject private var leds = LEDStore.shared

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            if let button = button {
                let base = Color(hex: button.color, fallback: fallbackColor)
                let neon = Theme.style == .neon
                let glass = Theme.style == .glass
                let fx = IconFx.kind(button.symbol)
                let breathing = !conn.renders.isEmpty && DeckButtonView.isRenderButton(button)
                let ledOn = button.led == true && leds.isOn(button.id)
                let radius = side * 0.17
                let depth = max(3, side * 0.045)         // height of the key "skirt"
                ZStack {
                    // 1) the skirt: darker body under the cap, visible as a lip at the bottom
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .fill(neon ? Color.black.opacity(0.4) : base.opacity(0.55))
                        .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Color.black.opacity(0.45)))
                        .offset(y: depth)
                        .opacity(pressed || glass ? 0 : 1)

                    // 2) the cap itself
                    ZStack {
                        if glass {
                            // frosted glass: the living background shows through, tinted with the button colour
                            RoundedRectangle(cornerRadius: radius, style: .continuous)
                                .fill(.ultraThinMaterial)
                            RoundedRectangle(cornerRadius: radius, style: .continuous)
                                .fill(LinearGradient(colors: [base.opacity(pressed ? 0.62 : 0.40), base.opacity(pressed ? 0.45 : 0.18)],
                                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                            RoundedRectangle(cornerRadius: radius, style: .continuous)
                                .fill(LinearGradient(colors: [Color.white.opacity(0.22), .clear], startPoint: .top, endPoint: .center))
                                .padding(1)
                            RoundedRectangle(cornerRadius: radius, style: .continuous)
                                .strokeBorder(LinearGradient(colors: [Color.white.opacity(0.55), Color.white.opacity(0.06), base.opacity(0.5)],
                                                             startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.2)
                        } else if neon {
                            RoundedRectangle(cornerRadius: radius, style: .continuous)
                                .fill(Theme.raised.opacity(pressed ? 0.95 : 0.7))
                            RoundedRectangle(cornerRadius: radius, style: .continuous)
                                .strokeBorder(base.opacity(pressed || ledOn ? 1 : 0.75), lineWidth: pressed ? 2.5 : 1.6)
                                .shadow(color: base.opacity(0.9), radius: pressed ? 12 : 6)
                        } else {
                            RoundedRectangle(cornerRadius: radius, style: .continuous)
                                .fill(LinearGradient(colors: [base.opacity(pressed ? 0.95 : 1.0),
                                                              base.opacity(pressed ? 0.80 : 0.68)],
                                                     startPoint: .top, endPoint: .bottom))
                            // soft light from above, like a real keycap
                            RoundedRectangle(cornerRadius: radius, style: .continuous)
                                .fill(LinearGradient(colors: [Color.white.opacity(pressed ? 0.05 : 0.22), .clear],
                                                     startPoint: .top, endPoint: .center))
                                .padding(1.5)
                            RoundedRectangle(cornerRadius: radius, style: .continuous)
                                .strokeBorder(LinearGradient(colors: [Color.white.opacity(0.35), Color.white.opacity(0.04)],
                                                             startPoint: .top, endPoint: .bottom), lineWidth: 1)
                            // pressed: lights up from inside
                            if pressed {
                                RoundedRectangle(cornerRadius: radius, style: .continuous)
                                    .fill(RadialGradient(colors: [Color.white.opacity(0.28), .clear],
                                                         center: .center, startRadius: 0, endRadius: side * 0.6))
                            }
                        }

                        if let live = button.live {
                            VStack(spacing: side * 0.04) {
                                LiveButtonContent(kind: live, side: side,
                                                  wide: geo.size.width > geo.size.height * 1.4, accent: base)
                                if !button.label.isEmpty {
                                    Text(button.label)
                                        .font(.system(size: max(10, side * 0.09), weight: .bold, design: .rounded))
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.6)
                                        .opacity(0.8)
                                }
                            }
                            .foregroundColor(.white)
                            .padding(side * 0.08)
                        } else {
                        VStack(spacing: side * 0.05) {
                            if let img = button.icon == true ? conn.buttonIcons[button.id] : nil {
                                Image(uiImage: img)
                                    .resizable()
                                    .interpolation(.high)
                                    .aspectRatio(contentMode: .fit)
                                    .frame(width: side * 0.42, height: side * 0.42)
                                    .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
                                    .modifier(IconMotion(fx: .bounce, on: iconPhase, side: side))
                            } else if let symbol = Symbols.valid(button.symbol) {
                                Image(systemName: iconPhase ? fx.swapped(symbol) : symbol)
                                    .font(.system(size: side * 0.27, weight: .semibold))
                                    .frame(height: side * 0.34)
                                    .foregroundColor(neon ? base : .white)
                                    .shadow(color: neon ? base.opacity(0.8) : .black.opacity(0.25), radius: neon ? 6 : 1, y: neon ? 0 : 1)
                                    .modifier(IconMotion(fx: fx, on: iconPhase, side: side))
                            }
                            Text(button.label)
                                .font(.system(size: max(11, side * (button.icon == true || Symbols.valid(button.symbol) != nil ? 0.12 : 0.165)),
                                              weight: .bold, design: .rounded))
                                .multilineTextAlignment(.center)
                                .lineLimit(2)
                                .minimumScaleFactor(0.6)
                                .shadow(color: .black.opacity(neon ? 0 : 0.3), radius: 1, y: 1)
                        }
                        .foregroundColor(.white)
                        .padding(side * 0.08)
                        }

                        // render running: the Render / Export button breathes
                        if breathing {
                            BreathingGlow(color: base, radius: radius)
                        }

                        // LED (on/off buttons): green dot that glows when on
                        if button.led == true {
                            Circle()
                                .fill(ledOn ? Color(red: 0.25, green: 1.0, blue: 0.5) : Color.black.opacity(0.45))
                                .overlay(Circle().strokeBorder(Color.white.opacity(ledOn ? 0.6 : 0.15), lineWidth: 1))
                                .frame(width: max(7, side * 0.075), height: max(7, side * 0.075))
                                .shadow(color: ledOn ? Color(red: 0.25, green: 1.0, blue: 0.5) : .clear, radius: ledOn ? 6 : 0)
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                                .padding(side * 0.09)
                                .animation(.easeOut(duration: 0.15), value: ledOn)
                        }

                        // confirmation: flash in the colour of the program the press went to,
                        // or red when it didn't go anywhere
                        if let flash = flash {
                            RoundedRectangle(cornerRadius: radius, style: .continuous)
                                .fill(flash.opacity(0.35))
                            RoundedRectangle(cornerRadius: radius, style: .continuous)
                                .strokeBorder(flash, lineWidth: 3)
                            Text(flashLabel)
                                .font(.system(size: max(9, side * 0.09), weight: .heavy))
                                .lineLimit(1)
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(Capsule().fill(flash))
                                .foregroundColor(.black)
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                                .padding(.bottom, side * 0.05)
                        }

                        if let badge = badgeSymbol(button.mode) {
                            Image(systemName: badge)
                                .font(.system(size: max(9, side * 0.1), weight: .bold))
                                .foregroundColor(.white.opacity(0.7))
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                                .padding(side * 0.08)
                        }
                    }
                    // light that follows the finger, like a holographic card
                    .overlay(
                        Group {
                            if let t = touch, tiltOn {
                                RoundedRectangle(cornerRadius: radius, style: .continuous)
                                    .fill(RadialGradient(colors: [Color.white.opacity(0.38), Color.white.opacity(0.0)],
                                                         center: UnitPoint(x: t.x, y: t.y),
                                                         startRadius: 0, endRadius: side * 0.75))
                                    .blendMode(.plusLighter)
                                    .allowsHitTesting(false)
                            }
                        }
                    )
                    // the cap leans towards the finger (3D)
                    .rotation3DEffect(.degrees(tiltOn ? Double(((touch?.y ?? 0.5) - 0.5) * -16) : 0),
                                      axis: (x: 1, y: 0, z: 0), perspective: 0.7)
                    .rotation3DEffect(.degrees(tiltOn ? Double(((touch?.x ?? 0.5) - 0.5) * 16) : 0),
                                      axis: (x: 0, y: 1, z: 0), perspective: 0.7)
                    // the cap sinks onto the skirt when pressed
                    .offset(y: pressed ? depth : 0)
                }
                .padding(.bottom, depth)
                .offset(x: shake)
                .shadow(color: (neon ? base : Color.black).opacity(pressed ? (neon ? 0.7 : 0.2) : (neon ? 0.25 : (glass ? 0.25 : 0.45))),
                        radius: pressed ? 4 : 10, y: pressed ? 1 : 6)
                .shadow(color: base.opacity(pressed && !neon ? 0.55 : 0), radius: 14)
                .animation(.spring(response: 0.16, dampingFraction: 0.6), value: pressed)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            if tiltOn {
                                let w = max(geo.size.width, 1), h = max(geo.size.height, 1)
                                let p = CGPoint(x: min(max(value.location.x / w, 0), 1), y: min(max(value.location.y / h, 0), 1))
                                withAnimation(.interactiveSpring(response: 0.18, dampingFraction: 0.7)) { touch = p }
                            }
                            if !pressed {
                                pressed = true
                                if button.led == true { leds.toggle(button.id) }
                                if iconAnim { playIcon(fx) }
                                onDown()
                            }
                        }
                        .onEnded { _ in
                            withAnimation(.spring(response: 0.4, dampingFraction: 0.55)) { touch = nil }
                            if pressed {
                                pressed = false
                                onUp()
                            }
                        }
                )
                .onDisappear {
                    if pressed {
                        pressed = false
                        onUp()
                    }
                }
                .onChange(of: ack) { a in
                    guard let a = a, Date().timeIntervalSince(a.at) < 2 else { return }
                    if a.ok {
                        let st = DeckButtonView.appStyle(a.app)
                        flashLabel = "→ " + st.1
                        withAnimation(.easeOut(duration: 0.08)) { flash = st.0 }
                    } else {
                        flashLabel = a.reason ?? "S'u dërgua"
                        // the press didn't arrive: put the LED back
                        if button.led == true { leds.toggle(button.id) }
                        withAnimation(.easeOut(duration: 0.08)) { flash = Color(red: 1, green: 0.25, blue: 0.25) }
                        withAnimation(.easeInOut(duration: 0.06).repeatCount(5, autoreverses: true)) { shake = 7 }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { shake = 0 }
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + (a.ok ? 0.6 : 1.4)) {
                        withAnimation(.easeOut(duration: 0.35)) { flash = nil }
                    }
                }
            } else {
                RoundedRectangle(cornerRadius: side * 0.17, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.05), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
            }
        }
    }

    private func playIcon(_ fx: IconFx) {
        withAnimation(.spring(response: 0.2, dampingFraction: 0.45)) { iconPhase = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + (fx == .spin ? 0.45 : 0.28)) {
            if fx == .spin {
                var t = Transaction()
                t.disablesAnimations = true
                withTransaction(t) { iconPhase = false }
            } else {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.55)) { iconPhase = false }
            }
        }
    }

    static func isRenderButton(_ b: DeckButton) -> Bool {
        let l = b.label.lowercased()
        let sym = (b.symbol ?? "").lowercased()
        return ["render", "eksport", "export", "queue", "encoder"].contains { l.contains($0) }
            || sym.contains("square.and.arrow.up")
    }

    private func badgeSymbol(_ mode: String?) -> String? {
        switch mode {
        case "hold": return Symbols.valid("hand.point.down.fill") ?? Symbols.valid("hand.tap.fill")
        case "repeat": return Symbols.valid("repeat")
        default: return nil
        }
    }
}


// MARK: - Icon motion

/// How an icon moves when its button is pressed, chosen from the SF Symbol name.
enum IconFx: Equatable {
    case cut, play, down, up, spin, heart, wiggle, star, bounce

    static func kind(_ symbol: String?) -> IconFx {
        let s = (symbol ?? "").lowercased()
        if s.contains("scissors") { return .cut }
        if s.contains("play") || s.contains("pause") { return .play }
        if s.contains("arrow.down") || s.contains("tray.and.arrow.down") || s.contains("square.and.arrow.down") { return .down }
        if s.contains("arrow.up") || s.contains("paperplane") { return .up }
        if s.contains("arrow.clockwise") || s.contains("arrow.counterclockwise") || s.contains("repeat")
            || s.contains("arrow.triangle") || s.contains("gobackward") || s.contains("goforward") || s.contains("gear") { return .spin }
        if s.contains("heart") { return .heart }
        if s.contains("trash") || s.contains("bell") || s.contains("xmark") { return .wiggle }
        if s.contains("star") || s.contains("sparkle") || s.contains("wand") { return .star }
        return .bounce
    }

    /// Play turns into pause (and back) while pressed.
    func swapped(_ symbol: String) -> String {
        guard self == .play else { return symbol }
        let other = symbol.contains("play") ? symbol.replacingOccurrences(of: "playpause", with: "pause")
                                                    .replacingOccurrences(of: "play", with: "pause")
                                            : symbol.replacingOccurrences(of: "pause", with: "play")
        return Symbols.valid(other) ?? symbol
    }
}

struct IconMotion: ViewModifier {
    let fx: IconFx
    let on: Bool
    let side: CGFloat

    func body(content: Content) -> some View {
        content
            .scaleEffect(on ? scale : 1)
            .rotationEffect(.degrees(on ? rotation : 0))
            .offset(y: on ? dy : 0)
    }

    private var scale: CGFloat {
        switch fx {
        case .heart: return 1.35
        case .star: return 1.25
        case .play, .bounce: return 1.2
        case .cut, .wiggle: return 1.08
        default: return 1.1
        }
    }

    private var rotation: Double {
        switch fx {
        case .cut: return -28
        case .wiggle: return 16
        case .spin: return 360
        case .star: return 72
        default: return 0
        }
    }

    private var dy: CGFloat {
        switch fx {
        case .down: return side * 0.07
        case .up: return -side * 0.07
        default: return 0
        }
    }
}

/// Soft pulsing light around a button (render running).
struct BreathingGlow: View {
    let color: Color
    let radius: CGFloat
    @State private var inhale = false

    var body: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .strokeBorder(color.opacity(inhale ? 0.95 : 0.25), lineWidth: inhale ? 3 : 1.5)
            .background(RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(Color.white.opacity(inhale ? 0.14 : 0.0)))
            .shadow(color: color.opacity(inhale ? 0.9 : 0.2), radius: inhale ? 16 : 4)
            .onAppear {
                withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) { inhale = true }
            }
            .allowsHitTesting(false)
    }
}
