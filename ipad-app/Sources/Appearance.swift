import SwiftUI
import UIKit

// MARK: - Settings

enum DeckTheme: String, CaseIterable, Identifiable {
    case studio, glass, oled, neon, brand
    var id: String { rawValue }

    var title: String {
        switch self {
        case .studio: return "Studio"
        case .glass: return "Xham"
        case .oled: return "OLED"
        case .neon: return "Neon"
        case .brand: return "Brendi"
        }
    }

    var subtitle: String {
        switch self {
        case .studio: return "E errët, e rafinuar"
        case .glass: return "Butona xhami, sfondi duket përmes"
        case .oled: return "E zezë e plotë – për natën"
        case .neon: return "Kontur me dritë"
        case .brand: return "Me ngjyrën tënde"
        }
    }
}

/// Appearance options (stored on the iPad).
enum Appearance {
    static let themeKey = "usbdeck.theme"
    static let brandKey = "usbdeck.brandAccent"
    static let glowKey = "usbdeck.appGlow"
    static let videoKey = "usbdeck.ambientVideo"
    static let stripKey = "usbdeck.statusStrip"
    static let rippleKey = "usbdeck.ripple"
    static let iconAnimKey = "usbdeck.iconAnim"
    static let brandAutoKey = "usbdeck.brandAuto"
    static let slimKey = "usbdeck.sidebarSlim"
    static let bootKey = "usbdeck.bootAnim"
    static let sleepKey = "usbdeck.sleepMinutes"      // clock -> black screen after N more minutes
    static let allowLockKey = "usbdeck.allowLock"     // let iPadOS switch the screen off completely
    static let pulseKey = "usbdeck.audioPulse"        // background reacts to the PC's sound
    static let tiltKey = "usbdeck.tilt"               // buttons tilt in 3D under the finger

    static var audioPulse: Bool {
        let d = UserDefaults.standard
        return (d.object(forKey: pulseKey) as? Bool ?? true) && (d.object(forKey: glowKey) as? Bool ?? true)
    }

    static var theme: DeckTheme {
        DeckTheme(rawValue: UserDefaults.standard.string(forKey: themeKey) ?? "") ?? .studio
    }
    static var brandHex: String { UserDefaults.standard.string(forKey: brandKey) ?? "#E8336D" }
    /// Ask the PC for the video colours only when they are shown.
    static var videoColors: Bool {
        let d = UserDefaults.standard
        return (d.object(forKey: videoKey) as? Bool ?? true) && (d.object(forKey: glowKey) as? Bool ?? true)
    }
}

extension Color {
    /// "#rrggbb" of a SwiftUI colour (for storing the brand colour).
    var hexString: String {
        let ui = UIColor(self)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        ui.getRed(&r, green: &g, blue: &b, alpha: &a)
        func c(_ v: CGFloat) -> Int { Int((max(0, min(1, v)) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", c(r), c(g), c(b))
    }
}

// MARK: - Living background

/// Soft colour clouds behind the deck. They take the colour of the program (After Effects = violet,
/// Premiere = blue-violet...) and, when "colours from the video" is on, the strongest colours of the
/// picture you are editing on the PC. Animated by Core Animation (cheap), not frame by frame.
struct AmbientBackground: View {
    @EnvironmentObject var conn: Connection
    let profileColor: Color
    @AppStorage(Appearance.glowKey) private var glow = true
    @AppStorage(Appearance.themeKey) private var themeRaw = DeckTheme.studio.rawValue
    @State private var drift = false

    @AppStorage(Appearance.brandAutoKey) private var brandAuto = true

    private var palette: [Color] {
        if brandAuto, let brand = conn.currentBrand, !brand.colors.isEmpty {
            let c = brand.colors.prefix(3).map { Color(hex: $0.hex, fallback: profileColor) }
            return c.count == 3 ? Array(c) : (c + [profileColor, c[0]]).prefix(3).map { $0 }
        }
        let video = conn.ambientColors.map { Color(hex: $0, fallback: profileColor) }
        switch video.count {
        case 0: return [profileColor, profileColor.opacity(0.7), Theme.accent.opacity(0.6)]
        case 1: return [video[0], profileColor, video[0].opacity(0.7)]
        case 2: return [video[0], video[1], profileColor]
        default: return Array(video.prefix(3))
        }
    }

    private var strength: Double {
        switch Theme.style {
        case .oled: return 0.22
        case .neon: return 0.42
        case .glass: return 0.5
        default: return 0.34
        }
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack {
                Theme.background
                if glow {
                    let p = palette
                    blob(p[0], size: w * 0.75)
                        .offset(x: drift ? -w * 0.30 : -w * 0.18, y: drift ? -h * 0.32 : -h * 0.18)
                    blob(p[1], size: w * 0.65)
                        .offset(x: drift ? w * 0.28 : w * 0.36, y: drift ? h * 0.30 : h * 0.12)
                    blob(p[2], size: w * 0.5)
                        .offset(x: drift ? w * 0.05 : -w * 0.12, y: drift ? h * 0.05 : h * 0.34)
                    PulseLayer(colors: p)
                    // vignette keeps the edges dark so buttons stay readable
                    RadialGradient(colors: [.clear, Theme.background.opacity(0.85)],
                                   center: .center, startRadius: min(w, h) * 0.2, endRadius: max(w, h) * 0.75)
                }
            }
            .frame(width: w, height: h)
            .animation(.easeInOut(duration: 1.4), value: conn.ambientColors)
            .animation(.easeInOut(duration: 1.4), value: conn.currentBrand?.id)
            .animation(.easeInOut(duration: 0.9), value: profileColor)
        }
        .ignoresSafeArea()
        .onAppear {
            withAnimation(.easeInOut(duration: 14).repeatForever(autoreverses: true)) { drift = true }
        }
    }

    private func blob(_ color: Color, size: CGFloat) -> some View {
        Circle()
            .fill(color.opacity(strength))
            .frame(width: size, height: size)
            .blur(radius: size * 0.22)
    }
}

// MARK: - LED buttons

/// On/off state of the LED buttons (Mute, Snap, Ripple...), kept on the iPad.
final class LEDStore: ObservableObject {
    static let shared = LEDStore()
    @Published private(set) var on: Set<String>
    private let key = "usbdeck.ledOn"

    private init() {
        on = Set(UserDefaults.standard.stringArray(forKey: key) ?? [])
    }

    func toggle(_ id: String) {
        if on.contains(id) { on.remove(id) } else { on.insert(id) }
        UserDefaults.standard.set(Array(on), forKey: key)
    }

    func isOn(_ id: String) -> Bool { on.contains(id) }
}

// MARK: - Status strip (top of the deck)

struct StatusStrip: View {
    @EnvironmentObject var conn: Connection
    let profile: Profile
    @State private var now = Date()
    private let tick = Timer.publish(every: 15, on: .main, in: .common).autoconnect()

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 0) {
                Text(timeText)
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .monospacedDigit()
                Text(dateText)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(Theme.textDim)
            }

            Rectangle().fill(Color.white.opacity(0.1)).frame(width: 1, height: 30)

            HStack(spacing: 8) {
                Image(systemName: Symbols.valid(profile.symbol) ?? "square.grid.2x2")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(Color(hex: profile.color, fallback: Theme.accent))
                VStack(alignment: .leading, spacing: 0) {
                    Text(profile.name)
                        .font(.system(size: 20, weight: .heavy, design: .rounded))
                        .lineLimit(1)
                    if let project = conn.timeSummary?.current?.project, !project.isEmpty {
                        Text(project)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(Theme.textDim)
                            .lineLimit(1)
                    }
                }
            }

            Spacer(minLength: 8)

            if let brand = conn.currentBrand {
                HStack(spacing: 6) {
                    HStack(spacing: -4) {
                        ForEach(Array(brand.colors.prefix(4).enumerated()), id: \.offset) { _, c in
                            Circle().fill(Color(hex: c.hex, fallback: .gray))
                                .frame(width: 14, height: 14)
                                .overlay(Circle().strokeBorder(Color.black.opacity(0.4), lineWidth: 1))
                        }
                    }
                    Text(brand.name).font(.system(size: 12, weight: .bold, design: .rounded)).lineLimit(1)
                }
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(Capsule().fill(Color.white.opacity(0.07)))
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.08)))
                .transition(.opacity.combined(with: .scale))
            }

            if let r = conn.renders.values.first {
                chip(symbol: "film", text: r.percent.map { "Render \(Int($0))%" } ?? "Render…", color: Theme.accent)
            }
            if let total = conn.timeSummary?.total, total > 0, conn.timeSummary?.range == "today" {
                chip(symbol: "timer", text: "Sot " + duration(total), color: Color.white.opacity(0.75))
            }
        }
        .foregroundColor(.white)
        .onReceive(tick) { now = $0 }
    }

    private var timeText: String {
        let f = DateFormatter(); f.dateFormat = "HH:mm"; return f.string(from: now)
    }

    private var dateText: String {
        let f = DateFormatter(); f.locale = Locale(identifier: "sq_AL"); f.dateFormat = "EEEE, d MMMM"
        return f.string(from: now).capitalized
    }

    private func duration(_ s: Int) -> String {
        let h = s / 3600, m = (s % 3600) / 60
        return h > 0 ? "\(h)h \(m)m" : "\(m)m"
    }

    private func chip(symbol: String, text: String, color: Color) -> some View {
        HStack(spacing: 5) {
            Image(systemName: symbol).font(.system(size: 11, weight: .bold))
            Text(text).font(.system(size: 12, weight: .bold, design: .rounded)).monospacedDigit()
        }
        .foregroundColor(color)
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(Capsule().fill(Color.white.opacity(0.07)))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.08)))
    }
}

// MARK: - Buttons arrive in a wave

struct WaveIn: ViewModifier {
    let index: Int
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .scaleEffect(shown ? 1 : 0.86)
            .offset(y: shown ? 0 : 14)
            .onAppear {
                withAnimation(.spring(response: 0.42, dampingFraction: 0.72).delay(Double(index) * 0.018)) {
                    shown = true
                }
            }
    }
}

// MARK: - "Pamja" sheet

struct AppearanceSheet: View {
    @EnvironmentObject var conn: Connection
    @Environment(\.dismiss) private var dismiss
    @AppStorage(Appearance.themeKey) private var themeRaw = DeckTheme.studio.rawValue
    @AppStorage(Appearance.brandKey) private var brandHex = "#E8336D"
    @AppStorage(Appearance.glowKey) private var glow = true
    @AppStorage(Appearance.videoKey) private var video = true
    @AppStorage(Appearance.stripKey) private var strip = true
    @AppStorage(Appearance.rippleKey) private var ripple = true
    @AppStorage(Appearance.iconAnimKey) private var iconAnim = true
    @AppStorage(Appearance.brandAutoKey) private var brandAuto = true
    @AppStorage(Appearance.slimKey) private var slim = true
    @AppStorage(Appearance.bootKey) private var boot = true
    @AppStorage("usbdeck.restMinutes") private var restMinutes = 5
    @AppStorage(Appearance.sleepKey) private var sleepMinutes = 10
    @AppStorage(Appearance.allowLockKey) private var allowLock = false
    @AppStorage(Appearance.pulseKey) private var pulse = true
    @AppStorage(Appearance.tiltKey) private var tilt = true

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Group {
                    Text("Tema").font(.headline)
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        ForEach(DeckTheme.allCases) { t in themeCard(t) }
                    }

                    if themeRaw == DeckTheme.brand.rawValue {
                        ColorPicker("Ngjyra e brendit", selection: Binding(
                            get: { Color(hex: brandHex, fallback: .pink) },
                            set: { brandHex = $0.hexString }), supportsOpacity: false)
                            .font(.system(size: 16, weight: .semibold))
                    }
                    }

                    Group {
                    Text("Sfondi").font(.headline)
                    Toggle("Shkëlqim me ngjyrën e programit", isOn: $glow)
                        .onChange(of: glow) { _ in
                            conn.setAmbient(Appearance.videoColors)
                            conn.setPulse(Appearance.audioPulse)
                        }
                    Toggle("Ngjyrat nga videoja që po monton", isOn: $video)
                        .disabled(!glow)
                        .onChange(of: video) { _ in conn.setAmbient(Appearance.videoColors) }
                    Text("Sfondi merr ngjyrat më të forta të asaj që sheh në PC (pa ndërfaqen gri të programit). Kapet një pamje e vogël çdo 1.5 sekonda – nuk e ngarkon PC-në.")
                        .font(.system(size: 12)).foregroundColor(Theme.textDim)
                    }

                    Group {
                    Toggle("Sfondi pulson me zërin e PC-së (muzika, timeline-i)", isOn: $pulse)
                        .disabled(!glow)
                        .onChange(of: pulse) { _ in conn.setPulse(Appearance.audioPulse) }
                    Toggle("Ngjyrat e brendit sipas projektit të hapur", isOn: $brandAuto)
                    Text("Kur emri i projektit përmban emrin e një brendi (p.sh. “Vera_Reklama.prproj” → Vera), sfondi merr ngjyrat e atij brendi.")
                        .font(.system(size: 12)).foregroundColor(Theme.textDim)
                    }

                    Group {
                    Text("Lëvizja").font(.headline)
                    Toggle("Valë drite kur shtyp një buton", isOn: $ripple)
                    Toggle("Ikona që lëvizin kur i shtyp", isOn: $iconAnim)
                    Toggle("Butoni anohet në 3D nën gisht", isOn: $tilt)
                    Toggle("Animacion kur lidhet kablloja", isOn: $boot)
                    }

                    Group {
                    Text("Hapësira").font(.headline)
                    Toggle("Ora, projekti dhe render-i sipër butonave", isOn: $strip)
                    Toggle("Sidebar i hollë (vetëm ikona, hapet me prekje)", isOn: $slim)
                    }

                    Group {
                    Text("Kur nuk e përdor").font(.headline)
                    Picker("Ora e pushimit pas", selection: $restMinutes.animation()) {
                        Text("Kurrë").tag(0); Text("2 min").tag(2); Text("5 min").tag(5)
                        Text("10 min").tag(10); Text("20 min").tag(20)
                    }
                    Picker("Ekrani fiket (i zi) pas edhe", selection: $sleepMinutes) {
                        Text("Kurrë").tag(0); Text("2 min").tag(2); Text("5 min").tag(5)
                        Text("10 min").tag(10); Text("30 min").tag(30)
                    }
                    .disabled(restMinutes == 0)
                    Toggle("Lëre iPad-in të fiket plotësisht (kursen baterinë)", isOn: $allowLock)
                        .disabled(restMinutes == 0 || sleepMinutes == 0)
                    Text("Ekrani i zi: ndriçimi shkon në minimum dhe nuk shfaqet asgjë – një prekje dhe je prapë te butonat. Me “fiket plotësisht”, iPad-i fik ekranin vetë sipas Auto-Lock; kur e zgjon, hapet direkt USB Deck (nëse ke kod, iPad-i ta kërkon).")
                        .font(.system(size: 12)).foregroundColor(Theme.textDim)
                    }

                    Group {
                    Text("Butonat").font(.headline)
                    Text("Foto të veta dhe dritën LED (ndez/fik) i vendos te editori në PC: kliko butonin → “Foto e vet” / “Drita LED”.")
                        .font(.system(size: 13)).foregroundColor(Theme.textDim)
                    }
                }
                .padding(22)
            }
            .navigationTitle("Pamja")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Mbyll") { dismiss() } }
            }
        }
        .navigationViewStyle(.stack)
    }

    private func themeCard(_ t: DeckTheme) -> some View {
        let sel = themeRaw == t.rawValue
        let accent: Color = {
            switch t {
            case .studio, .oled: return Color(red: 0.32, green: 0.55, blue: 1.0)
            case .glass: return Color(red: 0.45, green: 0.7, blue: 1.0)
            case .neon: return Color(red: 0.0, green: 0.88, blue: 1.0)
            case .brand: return Color(hex: brandHex, fallback: .pink)
            }
        }()
        let bg: Color = {
            switch t {
            case .glass: return Color(red: 0.1, green: 0.13, blue: 0.22)
            case .studio, .brand: return Color(red: 0.07, green: 0.075, blue: 0.09)
            case .oled: return .black
            case .neon: return Color(red: 0.04, green: 0.03, blue: 0.09)
            }
        }()
        return Button {
            withAnimation(.easeInOut(duration: 0.3)) { themeRaw = t.rawValue }
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    ForEach(0..<4, id: \.self) { i in
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(t == .neon ? Color.clear : (t == .glass ? Color.white.opacity(i == 0 ? 0.35 : 0.12) : (i == 0 ? accent : Color.white.opacity(0.12))))
                            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .strokeBorder(t == .neon ? accent.opacity(i == 0 ? 1 : 0.4) : Color.clear, lineWidth: 1.5))
                            .shadow(color: t == .neon ? accent.opacity(0.7) : .clear, radius: 4)
                            .frame(height: 28)
                    }
                }
                Text(t.title).font(.system(size: 16, weight: .bold, design: .rounded))
                Text(t.subtitle).font(.system(size: 12)).foregroundColor(.white.opacity(0.6))
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(bg))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(sel ? accent : Color.white.opacity(0.1), lineWidth: sel ? 2.5 : 1))
            .foregroundColor(.white)
        }
        .buttonStyle(.plain)
    }
}


// MARK: - Light wave from a pressed button

struct RippleRing: View {
    let color: Color
    let size: CGFloat
    @State private var grow = false

    var body: some View {
        ZStack {
            Circle()
                .stroke(color, lineWidth: grow ? 2 : 10)
                .shadow(color: color, radius: 12)
            Circle()
                .fill(RadialGradient(colors: [color.opacity(0.0), color.opacity(0.35)], center: .center,
                                     startRadius: 0, endRadius: size / 2))
        }
        .frame(width: size, height: size)
        .scaleEffect(grow ? 1 : 0.12)
        .opacity(grow ? 0 : 0.85)
        .blendMode(.plusLighter)
        .onAppear { withAnimation(.easeOut(duration: 0.7)) { grow = true } }
    }
}


// MARK: - "Power on" animation when the cable connects

/// Light runs up the cable into the logo, the 9 squares light up one by one, then the deck appears.
struct BootOverlay: View {
    @State private var cable: CGFloat = 0
    @State private var lit = 0
    @State private var glow = false

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let logoY = h / 2 - 20
            ZStack {
                Theme.background.opacity(0.97)
                // the cable
                Path { p in
                    p.move(to: CGPoint(x: w / 2, y: h + 10))
                    p.addLine(to: CGPoint(x: w / 2, y: logoY + 104))
                }
                .stroke(Color.white.opacity(0.08), style: StrokeStyle(lineWidth: 4, lineCap: .round))
                Path { p in
                    p.move(to: CGPoint(x: w / 2, y: h + 10))
                    p.addLine(to: CGPoint(x: w / 2, y: logoY + 104))
                }
                .trim(from: max(0, cable - 0.25), to: cable)
                .stroke(Theme.accent, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .shadow(color: Theme.accent, radius: 10)

                VStack(spacing: 22) {
                    VStack(spacing: 7) {
                        ForEach(0..<3, id: \.self) { r in
                            HStack(spacing: 7) {
                                ForEach(0..<3, id: \.self) { c in
                                    let i = r * 3 + c
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(i < lit ? Theme.accent : Color.white.opacity(0.08))
                                        .frame(width: 30, height: 30)
                                        .shadow(color: i < lit ? Theme.accent.opacity(0.9) : .clear, radius: glow ? 14 : 6)
                                }
                            }
                        }
                    }
                    .scaleEffect(glow ? 1.06 : 1)
                    VStack(spacing: 4) {
                        Text("USB Deck")
                            .font(.system(size: 30, weight: .heavy, design: .rounded))
                        Text("Lidhur me PC-në")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(Theme.ok)
                    }
                    .foregroundColor(.white)
                    .opacity(glow ? 1 : 0)
                }
                .position(x: w / 2, y: logoY)
            }
        }
        .ignoresSafeArea()
        .onAppear {
            withAnimation(.easeIn(duration: 0.5)) { cable = 1.25 }
            for i in 1...9 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.45 + Double(i) * 0.045) {
                    withAnimation(.easeOut(duration: 0.12)) { lit = i }
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.6)) { glow = true }
            }
        }
    }
}


// MARK: - The background breathes with the sound

/// Sound level of the PC (0...1), ~20 times a second. Kept apart from `Connection` so only the
/// glow redraws, not the whole screen.
final class AudioPulseModel: ObservableObject {
    static let shared = AudioPulseModel()
    @Published var level: Double = 0
}

struct PulseLayer: View {
    @ObservedObject private var pulse = AudioPulseModel.shared
    let colors: [Color]

    var body: some View {
        let lv = CGFloat(max(0, min(pulse.level, 1)))
        let c0 = colors.first ?? Theme.accent
        let ring = colors + [c0]
        GeometryReader { geo in
            ZStack {
                // light around the edges of the screen, stronger with the bass/loud parts
                RoundedRectangle(cornerRadius: 46, style: .continuous)
                    .strokeBorder(AngularGradient(colors: ring, center: .center), lineWidth: 22 + lv * 26)
                    .blur(radius: 26)
                    .opacity(Double(lv) * 0.95)
                // a soft wave rising from the bottom
                RadialGradient(colors: [c0.opacity(Double(lv) * 0.55), .clear],
                               center: .bottom, startRadius: 0,
                               endRadius: max(geo.size.width, geo.size.height) * (0.35 + lv * 0.45))
            }
        }
        .animation(.easeOut(duration: 0.12), value: pulse.level)
        .allowsHitTesting(false)
        .ignoresSafeArea()
    }
}
