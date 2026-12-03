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

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            if let button = button {
                let base = Color(hex: button.color, fallback: fallbackColor)
                ZStack {
                    RoundedRectangle(cornerRadius: side * 0.16, style: .continuous)
                        .fill(LinearGradient(colors: [base.opacity(pressed ? 1.0 : 0.92),
                                                      base.opacity(pressed ? 0.85 : 0.62)],
                                             startPoint: .top, endPoint: .bottom))
                    RoundedRectangle(cornerRadius: side * 0.16, style: .continuous)
                        .strokeBorder(Color.white.opacity(pressed ? 0.55 : 0.10), lineWidth: pressed ? 2 : 1)

                    VStack(spacing: side * 0.06) {
                        if let symbol = Symbols.valid(button.symbol) {
                            Image(systemName: symbol)
                                .font(.system(size: side * 0.28, weight: .semibold))
                                .frame(height: side * 0.34)
                        }
                        Text(button.label)
                            .font(.system(size: max(11, side * (Symbols.valid(button.symbol) == nil ? 0.17 : 0.125)),
                                          weight: .semibold))
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .minimumScaleFactor(0.6)
                    }
                    .foregroundColor(.white)
                    .padding(side * 0.08)

                    // confirmation: flash in the colour of the program the press went to,
                    // or red when it didn't go anywhere
                    if let flash = flash {
                        RoundedRectangle(cornerRadius: side * 0.16, style: .continuous)
                            .fill(flash.opacity(0.35))
                        RoundedRectangle(cornerRadius: side * 0.16, style: .continuous)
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
                .offset(x: shake)
                .scaleEffect(pressed ? 0.94 : 1.0)
                .shadow(color: base.opacity(pressed ? 0.6 : 0.0), radius: pressed ? 12 : 0)
                .animation(.easeOut(duration: 0.08), value: pressed)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { _ in
                            if !pressed {
                                pressed = true
                                onDown()
                            }
                        }
                        .onEnded { _ in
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
                        withAnimation(.easeOut(duration: 0.08)) { flash = Color(red: 1, green: 0.25, blue: 0.25) }
                        withAnimation(.easeInOut(duration: 0.06).repeatCount(5, autoreverses: true)) { shake = 7 }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { shake = 0 }
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + (a.ok ? 0.6 : 1.4)) {
                        withAnimation(.easeOut(duration: 0.35)) { flash = nil }
                    }
                }
            } else {
                RoundedRectangle(cornerRadius: side * 0.16, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.05), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
            }
        }
    }

    private func badgeSymbol(_ mode: String?) -> String? {
        switch mode {
        case "hold": return Symbols.valid("hand.point.down.fill") ?? Symbols.valid("hand.tap.fill")
        case "repeat": return Symbols.valid("repeat")
        default: return nil
        }
    }
}
