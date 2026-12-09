import SwiftUI

// MARK: - Panels that slide up from the bottom (dock items, quick actions, library)

enum HomeSheet: String, Identifiable {
    case programs, folders, web, versions, cuts, explorer, savedProjects, png
    var id: String { rawValue }
}

// MARK: - Top bar: programs always visible, search, render, clock

struct TopBar: View {
    @EnvironmentObject var conn: Connection
    @Binding var tool: Tool?
    @Binding var showPanel: Bool
    let dimmed: Bool
    let toggleDim: () -> Void
    @State private var now = Date()
    private let tick = Timer.publish(every: 15, on: .main, in: .common).autoconnect()

    var body: some View {
        HStack(spacing: 10) {
            if let t = tool {
                Button { tool = nil } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "chevron.left").font(.system(size: 14, weight: .heavy))
                        Text("Butonat").font(.system(size: 15, weight: .bold, design: .rounded))
                    }
                    .padding(.horizontal, 12).frame(height: 38)
                    .background(Capsule().fill(Theme.accent))
                }
                .buttonStyle(.plain)
                Text(t.title).font(.system(size: 18, weight: .heavy, design: .rounded)).lineLimit(1)
            } else {
                HStack(spacing: 7) {
                    ZStack(alignment: .bottomTrailing) {
                        Image(systemName: "square.grid.3x3.fill").foregroundColor(Theme.accent)
                            .font(.system(size: 18, weight: .bold))
                        Circle().fill(conn.connected ? Theme.ok : Theme.bad).frame(width: 8, height: 8)
                            .overlay(Circle().strokeBorder(Color.black, lineWidth: 1.5)).offset(x: 3, y: 3)
                    }
                    Text("USB Deck").font(.system(size: 16, weight: .heavy, design: .rounded))
                }
            }

            programChips

            Spacer(minLength: 6)

            barIcon("magnifyingglass", active: false) { DeckNav.search.post() }

            if let r = conn.renders.values.sorted(by: { $0.name < $1.name }).first {
                HStack(spacing: 5) {
                    Image(systemName: "film").font(.system(size: 12, weight: .bold))
                    Text(r.percent.map { "Render \(Int($0))%" } ?? "Render…")
                        .font(.system(size: 13, weight: .heavy, design: .rounded)).monospacedDigit()
                }
                .foregroundColor(Theme.accent)
                .padding(.horizontal, 12).frame(height: 34)
                .background(Capsule().fill(Theme.accent.opacity(0.15)))
                .contentShape(Capsule())
                .onTapGesture { DeckNav.lamp.post() }         // tap = the render lamp
            }

            PCAudioControls()

            barIcon(dimmed ? "sun.max.fill" : "moon.fill", active: dimmed, action: toggleDim)
            if tool == nil {
                barIcon(showPanel ? "sidebar.right" : "sidebar.squares.right", active: showPanel) {
                    withAnimation(.easeInOut(duration: 0.2)) { showPanel.toggle() }
                }
            }

            Text(clock).font(.system(size: 22, weight: .heavy, design: .rounded)).monospacedDigit()
        }
        .foregroundColor(.white)
        .padding(.horizontal, 16)
        .frame(height: 60)
        .background(Color.white.opacity(0.035).overlay(Rectangle().fill(Theme.stroke).frame(height: 1), alignment: .bottom))
        .onReceive(tick) { now = $0 }
    }

    private var programChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 5) {
                ForEach(conn.profiles) { p in
                    let active = p.id == conn.activeProfile?.id
                    let tint = Color(hex: p.color, fallback: Theme.accent)
                    Button {
                        conn.selectProfileManually(p.id)
                        tool = nil
                    } label: {
                        HStack(spacing: 6) {
                            Circle().fill(active ? Color.white : tint).frame(width: 8, height: 8)
                            Text(p.name).font(.system(size: 13, weight: .heavy, design: .rounded)).lineLimit(1)
                            if active && conn.autoFollow {
                                Text("AUTO").font(.system(size: 8, weight: .black))
                                    .padding(.horizontal, 5).padding(.vertical, 2)
                                    .background(Capsule().fill(Color.white.opacity(0.22)))
                            }
                        }
                        .padding(.horizontal, 12).frame(height: 34)
                        .background(RoundedRectangle(cornerRadius: 10).fill(active ? tint : Color.clear))
                        .foregroundColor(active ? .white : .white.opacity(0.7))
                    }
                    .buttonStyle(.plain)
                }
                // AUTO: follow the program that is in front on the PC
                Button { conn.autoFollow.toggle() } label: {
                    Image(systemName: conn.autoFollow ? "bolt.fill" : "bolt.slash.fill")
                        .font(.system(size: 12, weight: .bold))
                        .frame(width: 34, height: 34)
                        .foregroundColor(conn.autoFollow ? Color(red: 0.6, green: 1, blue: 0.7) : .white.opacity(0.5))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Auto-profil")
            }
            .padding(4)
            .background(RoundedRectangle(cornerRadius: 13).fill(Color.white.opacity(0.05)))
        }
        .frame(maxWidth: 560)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var clock: String {
        let f = DateFormatter(); f.dateFormat = "HH:mm"; return f.string(from: now)
    }

    private func barIcon(_ symbol: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .frame(width: 38, height: 38)
                .background(Circle().fill(active ? Theme.accent.opacity(0.35) : Theme.raised))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Quick actions (change with the program in front)

struct QuickAction: Identifiable {
    let id: String
    let symbol: String
    let title: String
    let tint: Color
    let run: () -> Void
}

struct QuickActionsCard: View {
    @EnvironmentObject var conn: Connection

    private var actions: [QuickAction] {
        let macro = QuickAction(id: "macro", symbol: "record.circle", title: "Regjistro makro",
                                tint: Color(red: 1, green: 0.35, blue: 0.35)) { conn.macroStart() }
        let focus = QuickAction(id: "focus", symbol: "scope", title: "Fokus", tint: .white) { DeckNav.focus.post() }
        switch activeAppKey(conn) {
        case "pr":
            return [
                QuickAction(id: "png", symbol: "number.square.fill", title: "Numrat PNG → render",
                            tint: Color(red: 0.3, green: 0.75, blue: 1)) { DeckNav.png.post() },
                QuickAction(id: "versions", symbol: "square.stack.3d.down.right.fill", title: "Versione me tekst",
                            tint: Color(red: 0.6, green: 0.5, blue: 1)) { DeckNav.versions.post() },
                QuickAction(id: "cuts", symbol: "scissors", title: "Hiq pjesë nga komenti",
                            tint: Color(red: 1, green: 0.45, blue: 0.35)) { DeckNav.cuts.post() },
                QuickAction(id: "export", symbol: "paperplane.fill", title: "Eksporto",
                            tint: Theme.ok) { DeckNav.open(.premiere) },
                QuickAction(id: "explorer", symbol: "square.and.arrow.up.on.square.fill", title: "Dërgo nga Explorer",
                            tint: Color(red: 1, green: 0.25, blue: 0.25)) { DeckNav.explorer.post() },
                QuickAction(id: "marker", symbol: "mappin.circle.fill", title: "Marker",
                            tint: Color(red: 1, green: 0.8, blue: 0.2)) {
                    conn.send(["type": "ppro_marker", "name": "", "comment": "", "color": 0])
                },
                macro, focus,
            ]
        case "ae":
            return [
                QuickAction(id: "brands", symbol: "paintpalette.fill", title: "Brendet",
                            tint: Color(red: 0.95, green: 0.6, blue: 0.2)) { DeckNav.open(.brands) },
                QuickAction(id: "expr", symbol: "curlybraces", title: "Expressions",
                            tint: Color(red: 0.6, green: 0.5, blue: 1)) { DeckNav.open(.expressions) },
                QuickAction(id: "camp", symbol: "megaphone.fill", title: "Kampanjat",
                            tint: Color(red: 0.95, green: 0.45, blue: 0.3)) { DeckNav.open(.campaigns) },
                QuickAction(id: "prod", symbol: "shippingbox.fill", title: "Produktet",
                            tint: Color(red: 0.95, green: 0.7, blue: 0.3)) { DeckNav.open(.products) },
                macro, focus,
            ]
        default:
            return [
                QuickAction(id: "folders", symbol: "folder.fill", title: "Folders", tint: Theme.accent) { DeckNav.folders.post() },
                QuickAction(id: "programs", symbol: "square.grid.2x2.fill", title: "Programet",
                            tint: Color(red: 0.6, green: 0.45, blue: 1)) { DeckNav.programs.post() },
                QuickAction(id: "web", symbol: "globe", title: "Web",
                            tint: Color(red: 0.3, green: 0.7, blue: 1)) { DeckNav.web.post() },
                QuickAction(id: "explorer", symbol: "square.and.arrow.up.on.square.fill", title: "Dërgo nga Explorer",
                            tint: Color(red: 1, green: 0.25, blue: 0.25)) { DeckNav.explorer.post() },
                QuickAction(id: "dl", symbol: "arrow.down.circle.fill", title: "Shkarkimet",
                            tint: Theme.ok) { DeckNav.open(.downloads) },
                macro, focus,
            ]
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("VEPRIME TË SHPEJTA" + (conn.activeProfile.map { " · " + $0.name.uppercased() } ?? ""))
                .font(.system(size: 11, weight: .heavy))
                .foregroundColor(Theme.textDim)
                .lineLimit(1)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(actions) { a in
                    Button(action: a.run) {
                        HStack(spacing: 9) {
                            Image(systemName: Symbols.valid(a.symbol) ?? "circle")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundColor(a.tint)
                                .frame(width: 22)
                            Text(a.title)
                                .font(.system(size: 13, weight: .bold))
                                .lineLimit(2)
                                .minimumScaleFactor(0.8)
                                .multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 11).frame(height: 54)
                        .background(RoundedRectangle(cornerRadius: 13).fill(Theme.raised))
                        .foregroundColor(.white)
                    }
                    .buttonStyle(.plain)
                    .disabled(a.id == "macro" && (!conn.connected || conn.macro.state == "recording"))
                }
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18).fill(Theme.panel))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Theme.stroke))
    }
}

// MARK: - Dock

enum DockItem: Hashable {
    case programs, folders, web
    case tool(Tool)

    var key: String {
        switch self {
        case .programs: return "programs"
        case .folders: return "folders"
        case .web: return "web"
        case .tool(let t): return "tool:" + t.rawValue
        }
    }

    init?(key: String) {
        switch key {
        case "programs": self = .programs
        case "folders": self = .folders
        case "web": self = .web
        default:
            guard key.hasPrefix("tool:"), let t = Tool(rawValue: String(key.dropFirst(5))) else { return nil }
            self = .tool(t)
        }
    }

    var title: String {
        switch self {
        case .programs: return "Programet"
        case .folders: return "Folders"
        case .web: return "Web"
        case .tool(let t): return t.title
        }
    }

    var symbol: String {
        switch self {
        case .programs: return "square.grid.2x2.fill"
        case .folders: return "folder.fill"
        case .web: return "globe"
        case .tool(let t): return t.symbol
        }
    }

    var color: Color {
        switch self {
        case .programs: return Color(red: 0.55, green: 0.38, blue: 1)
        case .folders: return Color(red: 0.25, green: 0.5, blue: 0.95)
        case .web: return Color(red: 0.1, green: 0.65, blue: 0.9)
        case .tool(let t): return t.group.color
        }
    }

    static var everything: [DockItem] { [.programs, .folders, .web] + Tool.allCases.map { .tool($0) } }
    static let defaults = "programs,folders,web,tool:brands,tool:downloads,tool:mixer,tool:music"
}

struct DockBar: View {
    @EnvironmentObject var conn: Connection
    @Binding var tool: Tool?
    let badge: (Tool) -> Color?
    @AppStorage("usbdeck.dock") private var dockRaw = DockItem.defaults

    private var items: [DockItem] {
        dockRaw.split(separator: ",").compactMap { DockItem(key: String($0)) }
    }

    var body: some View {
        HStack(spacing: 4) {
            // the dock never gets wider than the screen: when it's full (e.g. music playing on a smaller
            // iPad) these buttons scroll sideways instead of the whole bar being cut on both sides
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(Array(items.enumerated()), id: \.offset) { i, item in
                        dockButton(item)
                            .contextMenu {
                                Text("Ndërro “\(item.title)” me…")
                                ForEach(DockItem.everything.filter { !items.contains($0) }, id: \.key) { other in
                                    Button { replace(i, with: other) } label: {
                                        Label(other.title, systemImage: Symbols.valid(other.symbol) ?? "circle")
                                    }
                                }
                            }
                    }
                }
            }
            .frame(maxWidth: CGFloat(items.count) * 78)
            .fixedSize(horizontal: false, vertical: true)
            Rectangle().fill(Color.white.opacity(0.12)).frame(width: 1, height: 46).padding(.horizontal, 4)
            fixedButton("square.grid.3x3.fill", "Të gjitha", Color.white.opacity(0.14)) { DeckNav.library.post() }
            fixedButton("paintbrush.fill", "Pamja", Color.white.opacity(0.14)) { DeckNav.appearance.post() }
            // music playing on the PC: cover, title, ⏮ ⏯ ⏭ (only while something plays)
            DockPlayer(openMusic: { tool = .music })
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color(red: 0.11, green: 0.11, blue: 0.17).opacity(0.95)))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color.white.opacity(0.09)))
        .shadow(color: .black.opacity(0.45), radius: 16, y: 6)
        .padding(.horizontal, 12)
        .padding(.bottom, 10)
    }

    private func replace(_ i: Int, with item: DockItem) {
        var list = items
        guard i < list.count else { return }
        list[i] = item
        dockRaw = list.map { $0.key }.joined(separator: ",")
    }

    private func open(_ item: DockItem) {
        switch item {
        case .programs: DeckNav.programs.post()
        case .folders: DeckNav.folders.post()
        case .web: DeckNav.web.post()
        case .tool(let t): tool = (tool == t) ? nil : t
        }
    }

    private func dockButton(_ item: DockItem) -> some View {
        var active = false
        var dot: Color?
        if case .tool(let t) = item {
            active = tool == t
            dot = badge(t)
        }
        return Button { open(item) } label: {
            VStack(spacing: 5) {
                Image(systemName: Symbols.valid(item.symbol) ?? "circle")
                    .font(.system(size: 21, weight: .semibold))
                    .frame(width: 48, height: 46)
                    .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(item.color))
                    .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .strokeBorder(Color.white, lineWidth: active ? 2.5 : 0))
                    .overlay(Circle().fill(dot ?? .clear).frame(width: 9, height: 9)
                        .overlay(Circle().strokeBorder(Color.black.opacity(dot == nil ? 0 : 0.6), lineWidth: 1.5))
                        .offset(x: 4, y: -4), alignment: .topTrailing)
                Text(item.title).font(.system(size: 10, weight: .bold)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(width: 74)
            .foregroundColor(.white)
        }
        .buttonStyle(.plain)
    }

    private func fixedButton(_ symbol: String, _ title: String, _ bg: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.system(size: 20, weight: .semibold))
                    .frame(width: 48, height: 46)
                    .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(bg))
                Text(title).font(.system(size: 10, weight: .bold)).lineLimit(1)
            }
            .frame(width: 74)
            .foregroundColor(.white)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - "Të gjitha" (all tools in 4 columns)

struct LibraryView: View {
    @EnvironmentObject var conn: Connection
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var prefs = ToolPrefs.shared

    private struct Entry: Identifiable {
        let id: String
        let symbol: String
        let title: String
        let text: String
        let isNew: Bool
        let go: () -> Void
    }

    private func entries(_ g: ToolGroup) -> [Entry] {
        var out: [Entry] = prefs.tools(in: g, app: activeAppKey(conn)).map { t in
            Entry(id: t.rawValue, symbol: t.symbol, title: t.title, text: t.subtitle, isNew: false) { DeckNav.open(t) }
        }
        switch g {
        case .edit:
            out.insert(Entry(id: "versions", symbol: "square.stack.3d.down.right.fill", title: "Versione me tekst",
                             text: "4 numra telefoni = 4 render-a", isNew: true) { DeckNav.versions.post() }, at: 1)
            out.insert(Entry(id: "cuts", symbol: "scissors", title: "Hiq pjesë nga komenti",
                             text: "“1;31-1;45 hjeke” → hiqet nga të gjitha track-et", isNew: true) { DeckNav.cuts.post() }, at: 2)
            out.append(Entry(id: "macro", symbol: "record.circle", title: "Regjistro makro",
                             text: "Veprimet në PC → një buton", isNew: true) { conn.macroStart() })
            out.append(Entry(id: "focus", symbol: "scope", title: "Fokus",
                             text: "Vetëm 6 butonat më të përdorur", isNew: true) { DeckNav.focus.post() })
        case .share:
            out.insert(Entry(id: "png", symbol: "number.square.fill", title: "Numrat PNG",
                             text: "Ndërro PNG-në, render për çdo numër, pastaj WeTransfer", isNew: true) { DeckNav.png.post() }, at: 0)
            out.insert(Entry(id: "savedProjects", symbol: "folder.badge.gearshape", title: "Projektet",
                             text: "Numrat → një render për secilin → WeTransfer / YouTube", isNew: true) { DeckNav.savedProjects.post() }, at: 0)
            out.insert(Entry(id: "lamp", symbol: "lightbulb.fill", title: "Llamba e render-it",
                             text: "Ekrani mbushet me ngjyrë gjatë render-it", isNew: true) { DeckNav.lamp.post() }, at: 0)
            out.insert(Entry(id: "explorer", symbol: "square.and.arrow.up.on.square.fill", title: "Dërgo nga Explorer",
                             text: "Skedarët e zgjedhur → YouTube ose WeTransfer", isNew: true) { DeckNav.explorer.post() }, at: 0)
            out.insert(Entry(id: "yt", symbol: "play.rectangle.fill", title: "YouTube + Teams",
                             text: "Ngarko videon, dërgo linkun", isNew: true) { DeckNav.open(.downloads) }, at: 0)
            out.append(Entry(id: "web", symbol: "globe", title: "Web", text: "Faqet e tua në Chrome",
                             isNew: false) { DeckNav.web.post() })
            out.append(Entry(id: "folders", symbol: "folder.fill", title: "Folders", text: "Rrugët e dosjeve",
                             isNew: false) { DeckNav.folders.post() })
        case .studio:
            out.append(Entry(id: "programs", symbol: "square.grid.2x2.fill", title: "Programet",
                             text: "Hap programet e PC-së", isNew: false) { DeckNav.programs.post() })
        case .assets:
            break
        }
        return out
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 12) {
                    Text("Të gjitha mjetet").font(.system(size: 28, weight: .heavy, design: .rounded))
                    Spacer()
                    pill("magnifyingglass", "Kërko") { go { DeckNav.search.post() } }
                    pill("lightbulb.fill", "Çfarë mund të bëj?") { go { DeckNav.guide.post() } }
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.system(size: 16, weight: .bold))
                            .frame(width: 42, height: 42).background(Circle().fill(Theme.raised))
                    }
                    .buttonStyle(.plain)
                }
                ScrollView {
                    HStack(alignment: .top, spacing: 16) {
                        ForEach(ToolGroup.allCases) { g in column(g) }
                    }
                }
            }
            .padding(28)
            .foregroundColor(.white)
        }
    }

    private func go(_ action: @escaping () -> Void) {
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { action() }
    }

    private func pill(_ symbol: String, _ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.system(size: 14, weight: .bold))
                .padding(.horizontal, 14).frame(height: 42)
                .background(Capsule().fill(Theme.raised))
        }
        .buttonStyle(.plain)
    }

    private func column(_ g: ToolGroup) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: g.symbol)
                    .font(.system(size: 17, weight: .bold))
                    .frame(width: 38, height: 38)
                    .background(RoundedRectangle(cornerRadius: 10).fill(g.color))
                Text(g.title).font(.system(size: 20, weight: .heavy, design: .rounded))
            }
            .padding(.bottom, 4)
            ForEach(entries(g)) { e in
                Button { go(e.go) } label: {
                    HStack(spacing: 11) {
                        Image(systemName: Symbols.valid(e.symbol) ?? "circle")
                            .font(.system(size: 17, weight: .semibold))
                            .frame(width: 40, height: 40)
                            .background(RoundedRectangle(cornerRadius: 11).fill(g.color.opacity(0.3)))
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 5) {
                                Text(e.title).font(.system(size: 14, weight: .bold)).lineLimit(1)
                                if e.isNew {
                                    Text("E RE").font(.system(size: 8, weight: .black))
                                        .padding(.horizontal, 5).padding(.vertical, 2)
                                        .background(Capsule().fill(Theme.accent))
                                }
                            }
                            Text(e.text).font(.system(size: 11)).foregroundColor(Theme.textDim).lineLimit(2)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(9)
                    .background(RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(0.05)))
                    .foregroundColor(.white)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 22).fill(Color.white.opacity(0.05)))
        .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(Color.white.opacity(0.08)))
    }
}

// MARK: - Web (the websites, as a panel)

struct SitesSheet: View {
    @EnvironmentObject var conn: Connection
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationView {
            ScrollView {
                if conn.sites.isEmpty {
                    Text("Shtoji te editori në PC › 🌐 Webfaqet. Hapen në Chrome – në tab të ri nëse Chrome është i hapur.")
                        .font(.system(size: 14)).foregroundColor(Theme.textDim).padding(24)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 12)], spacing: 12) {
                    ForEach(conn.sites) { site in
                        Button {
                            conn.openSite(site.id)
                            dismiss()
                        } label: {
                            VStack(spacing: 9) {
                                Group {
                                    if let b64 = site.icon, !b64.isEmpty, let data = Data(base64Encoded: b64),
                                       let img = UIImage(data: data) {
                                        Image(uiImage: img).resizable().interpolation(.high)
                                            .aspectRatio(contentMode: .fit).padding(5)
                                            .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.92)))
                                    } else {
                                        Text(String(site.name.prefix(1)).uppercased())
                                            .font(.system(size: 22, weight: .heavy))
                                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                                            .background(RoundedRectangle(cornerRadius: 10).fill(Theme.accent))
                                    }
                                }
                                .frame(width: 46, height: 46)
                                Text(site.name).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                            }
                            .frame(maxWidth: .infinity).padding(.vertical, 14)
                            .background(RoundedRectangle(cornerRadius: 14).fill(Theme.raised))
                            .foregroundColor(.white)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(18)
            }
            .navigationTitle("Web")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Mbyll") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button { conn.requestSites() } label: { Image(systemName: "arrow.clockwise") }
                }
            }
        }
        .navigationViewStyle(.stack)
        .onAppear { conn.requestSites() }
    }
}

/// Programs / Folders panels (their own views) inside a sheet with a close button.
struct PanelSheet<Content: View>: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let content: (@escaping () -> Void) -> Content

    var body: some View {
        NavigationView {
            content({ dismiss() })
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Mbyll") { dismiss() } } }
        }
        .navigationViewStyle(.stack)
    }
}


// MARK: - PC volume, microphone, screenshot (top bar)

/// 🔊 tap = mute / unmute · hold = volume slider · 🎙️ tap = mute the mic · 📸 screenshot.
struct PCAudioControls: View {
    @EnvironmentObject var conn: Connection
    @State private var showVolume = false
    @State private var flash = false

    private var master: AudioLevel? {
        guard let m = conn.mixer, m.available else { return nil }
        return m.master
    }

    private var speakerSymbol: String {
        guard let m = master else { return "speaker.fill" }
        if m.muted || m.volume < 0.01 { return "speaker.slash.fill" }
        if m.volume < 0.34 { return "speaker.wave.1.fill" }
        if m.volume < 0.67 { return "speaker.wave.2.fill" }
        return "speaker.wave.3.fill"
    }

    var body: some View {
        HStack(spacing: 6) {
            // speaker: tap = mute, hold = slider
            HStack(spacing: 5) {
                Image(systemName: speakerSymbol).font(.system(size: 14, weight: .bold))
                if let m = master, !m.muted {
                    Text("\(Int((m.volume * 100).rounded()))").font(.system(size: 12, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                }
            }
            .padding(.horizontal, 11).frame(height: 38)
            .background(Capsule().fill(master?.muted == true ? Theme.bad : Theme.raised))
            .contentShape(Capsule())
            .onLongPressGesture(minimumDuration: 0.35) { showVolume = true }
            .onTapGesture { if master != nil { conn.toggleMute(target: "master", key: "") } }
            .opacity(master == nil ? 0.45 : 1)
            .popover(isPresented: $showVolume) {
                HStack(spacing: 12) {
                    Button { conn.toggleMute(target: "master", key: "") } label: {
                        Image(systemName: speakerSymbol).font(.system(size: 18, weight: .bold))
                            .frame(width: 44, height: 40)
                            .background(RoundedRectangle(cornerRadius: 10).fill(master?.muted == true ? Theme.bad : Theme.raised))
                    }
                    if let m = master {
                        HorizontalFader(value: m.volume, muted: m.muted) { v in
                            conn.setVolume(target: "master", key: "", value: v)
                        }
                        .frame(width: 260, height: 40)
                    } else {
                        Text("Zëri i PC-së s'është gati").font(.system(size: 13)).foregroundColor(Theme.textDim)
                    }
                }
                .padding(14)
                .foregroundColor(.white)
            }

            // microphone
            if let mic = conn.mixer?.mic {
                Button { conn.toggleMute(target: "mic", key: "") } label: {
                    Image(systemName: mic.muted ? "mic.slash.fill" : "mic.fill")
                        .font(.system(size: 14, weight: .bold))
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(mic.muted ? Theme.bad : Theme.raised))
                }
                .buttonStyle(.plain)
            }

            // screenshot of the PC
            Button {
                conn.screenshot()
                flash = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { flash = false }
            } label: {
                Image(systemName: "camera.fill")
                    .font(.system(size: 14, weight: .bold))
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(flash ? Color.white : Color(red: 0.48, green: 0.31, blue: 0.84)))
                    .foregroundColor(flash ? .black : .white)
                    .scaleEffect(flash ? 0.88 : 1)
                    .animation(.spring(response: 0.2, dampingFraction: 0.5), value: flash)
            }
            .buttonStyle(.plain)
            .disabled(!conn.connected)
            .opacity(conn.connected ? 1 : 0.5)
        }
        .foregroundColor(.white)
    }
}


// MARK: - Music in the dock

struct DockPlayer: View {
    @EnvironmentObject var conn: Connection
    @EnvironmentObject var np: NowPlaying
    let openMusic: () -> Void

    var body: some View {
        if np.available && np.active {
            HStack(spacing: 8) {
                Rectangle().fill(Color.white.opacity(0.12)).frame(width: 1, height: 46).padding(.horizontal, 2)
                Button(action: openMusic) {
                    HStack(spacing: 9) {
                        Group {
                            if let img = np.cover {
                                Image(uiImage: img).resizable().aspectRatio(contentMode: .fill)
                            } else {
                                Image(systemName: "music.note").font(.system(size: 18, weight: .bold))
                            }
                        }
                        .frame(width: 46, height: 46)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color(red: 0.95, green: 0.3, blue: 0.4)))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(np.title.isEmpty ? (np.app.isEmpty ? "Muzika" : np.app) : np.title)
                                .font(.system(size: 13, weight: .bold)).lineLimit(1)
                            Text(np.artist.isEmpty ? np.app : np.artist)
                                .font(.system(size: 11)).foregroundColor(Theme.textDim).lineLimit(1)
                        }
                        .frame(width: 120, alignment: .leading)
                    }
                }
                .buttonStyle(.plain)
                mediaButton("backward.fill") { conn.mediaCommand("prev") }
                mediaButton(np.playing ? "pause.fill" : "play.fill", big: true) { conn.mediaCommand("toggle") }
                mediaButton("forward.fill") { conn.mediaCommand("next") }
            }
            .foregroundColor(.white)
            .transition(.opacity.combined(with: .move(edge: .trailing)))
        }
    }

    private func mediaButton(_ symbol: String, big: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: big ? 18 : 14, weight: .bold))
                .frame(width: big ? 46 : 38, height: 46)
                .background(RoundedRectangle(cornerRadius: 12).fill(big ? Color.white.opacity(0.18) : Color.white.opacity(0.08)))
        }
        .buttonStyle(.plain)
    }
}
