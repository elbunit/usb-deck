import SwiftUI

/// "Dynamic Island" at the top of the screen: a black capsule that grows with an animation when
/// something happens (render started, backup, YouTube upload, connection, messages from the PC)
/// and shrinks again after a few seconds. While a render runs it stays small with the percentage.
struct IslandView: View {
    @EnvironmentObject var conn: Connection

    private struct Note: Equatable {
        let id = UUID()
        let icon: String        // SF Symbol name, or an emoji
        let title: String
        let subtitle: String?
        let color: Color
    }

    @State private var note: Note?
    @State private var hideWork: DispatchWorkItem?
    @State private var lastRenderCount = 0

    private var render: RenderEvent? { conn.renders.values.sorted { $0.name < $1.name }.first }

    var body: some View {
        let expanded = note != nil
        let compact = !expanded && render != nil
        ZStack {
            if expanded || compact {
                Capsule(style: .continuous)
                    .fill(Color.black)
                    .overlay(Capsule(style: .continuous).strokeBorder(Color.white.opacity(0.09), lineWidth: 1))
                    .shadow(color: .black.opacity(0.5), radius: expanded ? 18 : 6, y: 6)
                    .shadow(color: (note?.color ?? Theme.accent).opacity(expanded ? 0.35 : 0.15), radius: 20)

                if let n = note {
                    HStack(spacing: 14) {
                        iconView(n)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(n.title)
                                .font(.system(size: 16, weight: .bold, design: .rounded))
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            if let s = n.subtitle, !s.isEmpty {
                                Text(s)
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundColor(.white.opacity(0.6))
                                    .lineLimit(1)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 16)
                    .transition(.opacity.combined(with: .scale(scale: 0.8)))
                    .id(n.id)
                } else if let r = render {
                    HStack(spacing: 8) {
                        Image(systemName: "film")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(Theme.accent)
                        Text(r.name)
                            .font(.system(size: 12, weight: .semibold))
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        Text(r.percent.map { "\(Int($0))%" } ?? "…")
                            .font(.system(size: 13, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .foregroundColor(Theme.accent)
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 14)
                    .transition(.opacity)
                }
            }
        }
        .frame(width: expanded ? 440 : 230, height: expanded ? 66 : 34)
        .animation(.spring(response: 0.45, dampingFraction: 0.72), value: note)
        .animation(.spring(response: 0.45, dampingFraction: 0.72), value: render == nil)
        .padding(.top, 70)        // below the top bar, never over the programs
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .allowsHitTesting(expanded)
        .onTapGesture { hide() }
        .onChange(of: conn.toast) { text in
            guard let text = text, !text.isEmpty else { return }
            show(fromToast: text)
        }
        .onChange(of: conn.connected) { on in
            show(Note(icon: on ? "cable.connector" : "bolt.horizontal.circle",
                      title: on ? "U lidh me PC-në" : "Lidhja me PC-në u shkëput",
                      subtitle: on ? "Gati për punë" : "Kontrollo kabllon ose agjentin",
                      color: on ? Theme.ok : Theme.bad))
        }
        .onChange(of: conn.renders.count) { n in
            if n > lastRenderCount, let r = render {
                show(Note(icon: "film.stack", title: "Render-i filloi", subtitle: r.name, color: Theme.accent))
            }
            lastRenderCount = n
        }
        .onChange(of: conn.ytJob?.state) { st in
            guard let job = conn.ytJob else { return }
            if st == "done" {
                show(Note(icon: "play.rectangle.fill", title: "U ngarkua në YouTube", subtitle: job.title ?? job.name,
                          color: Color(red: 1, green: 0.2, blue: 0.2)))
            } else if st == "failed" {
                show(Note(icon: "exclamationmark.triangle.fill", title: "YouTube: ngarkimi dështoi",
                          subtitle: job.reason, color: Theme.bad))
            }
        }
    }

    @ViewBuilder private func iconView(_ n: Note) -> some View {
        ZStack {
            Circle().fill(n.color.opacity(0.22))
            if let sym = Symbols.valid(n.icon) {
                Image(systemName: sym)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(n.color)
            } else {
                Text(n.icon).font(.system(size: 20))
            }
        }
        .frame(width: 40, height: 40)
    }

    /// Toasts from the PC: a leading emoji becomes the icon, the rest the text.
    private func show(fromToast text: String) {
        var icon = "bell.fill"
        var body = text
        if let first = text.first, first.unicodeScalars.contains(where: { $0.properties.isEmojiPresentation || $0.properties.isEmoji && $0.value > 0x2000 }) {
            icon = String(first)
            body = String(text.dropFirst()).trimmingCharacters(in: .whitespaces)
        }
        var title = body, subtitle: String? = nil
        if let r = body.range(of: ": ") {
            title = String(body[..<r.lowerBound])
            subtitle = String(body[r.upperBound...])
        }
        let bad = text.lowercased().contains("dështoi") || text.lowercased().contains("gabim") || text.contains("❌")
        show(Note(icon: icon, title: title, subtitle: subtitle, color: bad ? Theme.bad : Theme.accent))
    }

    private func show(_ n: Note) {
        hideWork?.cancel()
        note = n
        let work = DispatchWorkItem { hide() }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.2, execute: work)
    }

    private func hide() {
        hideWork?.cancel()
        note = nil
    }
}

// MARK: - Focus mode

/// Only the 6 most used buttons of the program, very big, on a dark background.
struct FocusDeck: View {
    @EnvironmentObject var conn: Connection
    let profile: Profile
    let onExit: () -> Void

    private var buttons: [DeckButton] {
        var out: [DeckButton] = []
        var seen = Set<String>()
        // the ⭐ page (most used) comes first when the PC made one, then the profile's pages in order
        for page in profile.pages {
            for b in page.buttons.compactMap({ $0 }) where !seen.contains(b.id) && b.live == nil {
                seen.insert(b.id)
                out.append(b)
                if out.count == 6 { return out }
            }
        }
        return out
    }

    var body: some View {
        let list = buttons
        let accent = Color(hex: profile.color, fallback: Theme.accent)
        VStack(spacing: 18) {
            HStack {
                HStack(spacing: 10) {
                    Image(systemName: "scope")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(accent)
                    Text("Fokus · \(profile.name)")
                        .font(.system(size: 22, weight: .heavy, design: .rounded))
                }
                Spacer()
                Button(action: onExit) {
                    Label("Dil nga Fokusi", systemImage: "xmark")
                        .font(.system(size: 15, weight: .bold))
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(Capsule().fill(Color.white.opacity(0.1)))
                }
                .buttonStyle(.plain)
            }
            .foregroundColor(.white)

            GeometryReader { geo in
                let cols = 3, rows = 2
                let sp: CGFloat = 18
                let w = (geo.size.width - sp * CGFloat(cols - 1)) / CGFloat(cols)
                let h = (geo.size.height - sp * CGFloat(rows - 1)) / CGFloat(rows)
                VStack(spacing: sp) {
                    ForEach(0..<rows, id: \.self) { r in
                        HStack(spacing: sp) {
                            ForEach(0..<cols, id: \.self) { c in
                                let i = r * cols + c
                                let b: DeckButton? = i < list.count ? list[i] : nil
                                DeckButtonView(button: b, fallbackColor: accent,
                                               ack: b.flatMap { conn.acks[$0.id] },
                                               onDown: { if let b = b { conn.buttonEvent(b, profile: profile, down: true) } },
                                               onUp: { if let b = b { conn.buttonEvent(b, profile: profile, down: false) } })
                                    .frame(width: w, height: h)
                                    .modifier(WaveIn(index: i * 3))
                            }
                        }
                    }
                }
            }
        }
        .padding(28)
        .background(
            ZStack {
                Color.black.opacity(0.55)
                RadialGradient(colors: [accent.opacity(0.18), .clear], center: .center, startRadius: 50, endRadius: 700)
            }
            .ignoresSafeArea()
        )
    }
}
