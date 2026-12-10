import SwiftUI

// MARK: - Tools in 4 groups

enum ToolGroup: String, CaseIterable, Identifiable {
    case edit, assets, share, studio
    var id: String { rawValue }

    var title: String {
        switch self {
        case .edit: return "Montazh"
        case .assets: return "Materiale"
        case .share: return "Dërgo"
        case .studio: return "Studio"
        }
    }

    var symbol: String {
        switch self {
        case .edit: return "film.stack"
        case .assets: return "shippingbox.fill"
        case .share: return "paperplane.fill"
        case .studio: return "headphones"
        }
    }

    var color: Color {
        switch self {
        case .edit: return Color(red: 0.45, green: 0.38, blue: 1.0)
        case .assets: return Color(red: 0.95, green: 0.6, blue: 0.2)
        case .share: return Color(red: 0.2, green: 0.75, blue: 0.55)
        case .studio: return Color(red: 0.95, green: 0.35, blue: 0.5)
        }
    }

    var tools: [Tool] { Tool.allCases.filter { $0.group == self } }
}

extension Tool {
    var group: ToolGroup {
        switch self {
        case .premiere, .scopes, .beats, .expressions: return .edit
        case .brands, .products, .campaigns, .downloads, .projects, .docs: return .assets
        case .transfer, .revisions: return .share
        case .mixer, .music, .screen, .time, .ai: return .studio
        }
    }

    /// One sentence: what it is for.
    var subtitle: String {
        switch self {
        case .premiere: return "Markerët, sekuencat, eksporti dhe Versionet me tekst"
        case .scopes: return "Histogram dhe waveform i asaj që sheh në ekran"
        case .beats: return "Gjen ritmin e muzikës dhe vendos markerë"
        case .expressions: return "Expressions të gatshme për After Effects"
        case .brands: return "Ngjyrat, logot dhe fontet e çdo brendi"
        case .products: return "Fotot PNG të produkteve, me kërkim"
        case .campaigns: return "Shabllonet e kampanjave, gati për t'u hapur"
        case .downloads: return "Skedarët e fundit të shkarkuar, ngarko në YouTube"
        case .projects: return "Projektet e fundit, hapi me një prekje"
        case .docs: return "Dokumentet dhe skedarët që vijnë në iPad"
        case .transfer: return "Dërgo foto dhe video nga iPad-i te PC-ja"
        case .revisions: return "Korrigjimet e klientit si listë kontrolli"
        case .mixer: return "Volumi i PC-së dhe i çdo programi, mikrofoni"
        case .music: return "Muzika që luan në PC"
        case .screen: return "Shiko ekranin e PC-së në iPad"
        case .time: return "Sa kohë ke punuar për çdo projekt"
        case .ai: return "Pyet asistentin për montazh dhe ide"
        }
    }

    /// Programs where this tool matters most ("pr", "ae", "dr", "ps"); empty = everywhere.
    var apps: Set<String> {
        switch self {
        case .premiere, .beats: return ["pr"]
        case .scopes: return ["pr", "dr", "ae"]
        case .expressions: return ["ae"]
        case .brands: return ["ae", "pr", "ps"]
        case .products: return ["ps", "ae", "pr"]
        case .campaigns: return ["pr", "ae"]
        default: return []
        }
    }

    /// Extra words for the search.
    var keywords: String {
        switch self {
        case .premiere: return "marker eksport export render sekuenca versione numra telefoni media encoder"
        case .downloads: return "youtube ngarko shkarkime downloads"
        case .brands: return "logo ngjyra font brand"
        case .transfer: return "dërgo foto video airdrop"
        case .revisions: return "klienti korrigjime feedback"
        case .mixer: return "volum zë mikrofon mute"
        case .screen: return "monitor ekran mirror"
        case .time: return "koha orë timer"
        default: return ""
        }
    }
}

/// The program in front, as a short key ("pr", "ae", "dr", "ps").
func activeAppKey(_ conn: Connection) -> String {
    let p = conn.activeProfile
    let name = ((conn.activeAppName ?? "") + " " + (p?.id ?? "") + " " + (p?.name ?? "")).lowercased()
    if name.contains("afterfx") || name.contains("after effects") || name.contains("aftereffects") { return "ae" }
    if name.contains("premiere") { return "pr" }
    if name.contains("resolve") { return "dr" }
    if name.contains("photoshop") { return "ps" }
    return ""
}

// MARK: - What you use, what you hide

final class ToolPrefs: ObservableObject {
    static let shared = ToolPrefs()
    private let d = UserDefaults.standard

    @Published private(set) var hidden: Set<String>
    @Published private(set) var recent: [String]
    @Published private(set) var opens: [String: Int]

    private init() {
        hidden = Set(d.stringArray(forKey: "usbdeck.hiddenTools") ?? [])
        recent = d.stringArray(forKey: "usbdeck.recentTools") ?? []
        opens = (d.dictionary(forKey: "usbdeck.toolOpens") as? [String: Int]) ?? [:]
        if d.object(forKey: "usbdeck.firstRun") == nil {
            d.set(Date().timeIntervalSince1970, forKey: "usbdeck.firstRun")
        }
    }

    func record(_ t: Tool) {
        recent.removeAll { $0 == t.rawValue }
        recent.insert(t.rawValue, at: 0)
        recent = Array(recent.prefix(4))
        opens[t.rawValue, default: 0] += 1
        d.set(recent, forKey: "usbdeck.recentTools")
        d.set(opens, forKey: "usbdeck.toolOpens")
    }

    func isHidden(_ t: Tool) -> Bool { hidden.contains(t.rawValue) }

    func setHidden(_ t: Tool, _ h: Bool) {
        if h { hidden.insert(t.rawValue) } else { hidden.remove(t.rawValue) }
        d.set(Array(hidden), forKey: "usbdeck.hiddenTools")
    }

    var recentTools: [Tool] { recent.compactMap { Tool(rawValue: $0) }.filter { !isHidden($0) } }

    /// After a month: tools never opened (and not hidden yet), to suggest hiding them.
    var neverUsed: [Tool] {
        let first = d.double(forKey: "usbdeck.firstRun")
        guard first > 0, Date().timeIntervalSince1970 - first > 30 * 86400 else { return [] }
        return Tool.allCases.filter { (opens[$0.rawValue] ?? 0) == 0 && !isHidden($0) }
    }

    /// Visible tools of a group, the ones for the program in front first.
    func tools(in g: ToolGroup, app: String) -> [Tool] {
        g.tools.filter { !isHidden($0) }.sorted { a, b in
            let ra = a.apps.contains(app) ? 0 : 1, rb = b.apps.contains(app) ? 0 : 1
            return ra < rb
        }
    }
}

// MARK: - Navigation from anywhere (search, guide, handles)

enum DeckNav: String {
    case profiles, programs, folders, focus, appearance, guide, search, jog, web, library, versions, cuts, explorer, lamp, savedProjects, png

    static let name = Notification.Name("usbdeck.nav")
    static let toolName = Notification.Name("usbdeck.navTool")

    func post() { NotificationCenter.default.post(name: DeckNav.name, object: rawValue) }
    static func open(_ t: Tool) { NotificationCenter.default.post(name: DeckNav.toolName, object: t.rawValue) }
}

extension View {
    /// Run `action` when someone asks to open `which` (search result, guide "Try it", ...).
    func onDeckNav(_ which: DeckNav, perform action: @escaping () -> Void) -> some View {
        onReceive(NotificationCenter.default.publisher(for: DeckNav.name)) { n in
            if (n.object as? String) == which.rawValue { action() }
        }
    }
}

// MARK: - Sidebar: 4 groups + recent

struct SidebarGroups: View {
    @EnvironmentObject var conn: Connection
    @ObservedObject private var prefs = ToolPrefs.shared
    @Binding var tool: Tool?
    @Binding var expanded: ToolGroup?
    let badge: (Tool) -> Color?

    var body: some View {
        let app = activeAppKey(conn)
        VStack(alignment: .leading, spacing: 8) {
            Button { DeckNav.search.post() } label: {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                    Text("Kërko gjithçka…").lineLimit(1)
                    Spacer(minLength: 0)
                }
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.white.opacity(0.75))
                .padding(.horizontal, 10).frame(height: 36)
                .background(RoundedRectangle(cornerRadius: 10).fill(Theme.raised))
            }
            .buttonStyle(.plain)

            if !prefs.recentTools.isEmpty {
                Text("TË FUNDIT").font(.system(size: 10, weight: .heavy)).foregroundColor(Theme.textDim)
                HStack(spacing: 5) {
                    ForEach(prefs.recentTools, id: \.self) { t in
                        Button { tool = (tool == t) ? nil : t } label: {
                            Image(systemName: Symbols.valid(t.symbol) ?? "square.grid.2x2")
                                .font(.system(size: 15, weight: .semibold))
                                .frame(maxWidth: .infinity).frame(height: 38)
                                .background(RoundedRectangle(cornerRadius: 9)
                                    .fill(tool == t ? Theme.accent.opacity(0.9) : Theme.raised))
                                .overlay(Circle().fill(badge(t) ?? .clear).frame(width: 7, height: 7).padding(4),
                                         alignment: .topTrailing)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            ForEach(ToolGroup.allCases) { g in
                groupRow(g, app: app)
            }
        }
    }

    @ViewBuilder private func groupRow(_ g: ToolGroup, app: String) -> some View {
        let list = prefs.tools(in: g, app: app)
        let open = expanded == g
        let anyBadge = list.contains { badge($0) != nil }
        if !list.isEmpty {
            VStack(spacing: 4) {
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { expanded = open ? nil : g }
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: g.symbol)
                            .font(.system(size: 14, weight: .bold))
                            .frame(width: 30, height: 30)
                            .background(RoundedRectangle(cornerRadius: 8).fill(g.color.opacity(0.85)))
                        Text(g.title).font(.system(size: 15, weight: .bold, design: .rounded))
                        if anyBadge && !open { Circle().fill(Theme.accent).frame(width: 7, height: 7) }
                        Spacer(minLength: 0)
                        Text("\(list.count)").font(.system(size: 11, weight: .bold)).foregroundColor(Theme.textDim)
                        Image(systemName: open ? "chevron.up" : "chevron.down")
                            .font(.system(size: 10, weight: .heavy)).foregroundColor(Theme.textDim)
                    }
                    .padding(.horizontal, 8).frame(height: 42)
                    .background(RoundedRectangle(cornerRadius: 11).fill(open ? Theme.raised : Color.clear))
                }
                .buttonStyle(.plain)

                if open {
                    ForEach(list, id: \.self) { t in
                        toolRow(t, forApp: !app.isEmpty && t.apps.contains(app))
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
        }
    }

    private func toolRow(_ t: Tool, forApp: Bool) -> some View {
        Button {
            tool = (tool == t) ? nil : t
        } label: {
            HStack(spacing: 10) {
                Image(systemName: Symbols.valid(t.symbol) ?? "square.grid.2x2")
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 1) {
                    Text(t.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                    if forApp {
                        Text("për këtë program").font(.system(size: 9, weight: .semibold))
                            .foregroundColor(Theme.accent)
                    }
                }
                Spacer(minLength: 0)
                if let b = badge(t) { Circle().fill(b).frame(width: 7, height: 7) }
            }
            .padding(.horizontal, 10).frame(height: 36)
            .background(RoundedRectangle(cornerRadius: 9)
                .fill(tool == t ? Theme.accent.opacity(0.9) : Theme.raised.opacity(0.6)))
            .padding(.leading, 14)
        }
        .buttonStyle(.plain)
    }
}

/// Thin rail: search, recent tools, the 4 groups (a group opens the full sidebar).
struct RailGroups: View {
    @ObservedObject private var prefs = ToolPrefs.shared
    @Binding var tool: Tool?
    @Binding var expanded: ToolGroup?
    let openFull: () -> Void

    var body: some View {
        VStack(spacing: 6) {
            railButton("magnifyingglass", tint: Theme.raised, active: false) { DeckNav.search.post() }
            ForEach(prefs.recentTools, id: \.self) { t in
                railButton(Symbols.valid(t.symbol) ?? "square.grid.2x2", tint: Theme.raised, active: tool == t) {
                    tool = (tool == t) ? nil : t
                }
            }
            Rectangle().fill(Color.white.opacity(0.1)).frame(width: 30, height: 1).padding(.vertical, 2)
            ForEach(ToolGroup.allCases) { g in
                railButton(g.symbol, tint: g.color.opacity(0.85), active: false) {
                    expanded = g
                    openFull()
                }
            }
        }
    }

    private func railButton(_ symbol: String, tint: Color, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .frame(width: 48, height: 40)
                .background(RoundedRectangle(cornerRadius: 11).fill(active ? Theme.accent.opacity(0.9) : tint))
                .foregroundColor(.white)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Search everything

private struct SearchHit: Identifiable {
    let id: String
    let kind: String          // shown on the right
    let symbol: String
    let title: String
    let subtitle: String
    let action: () -> Void
}

struct SearchSheet: View {
    @EnvironmentObject var conn: Connection
    @Environment(\.dismiss) private var dismiss
    @State private var q = ""

    private func fold(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    private var hits: [SearchHit] {
        let words = fold(q).split(separator: " ").map(String.init).filter { !$0.isEmpty }
        guard !words.isEmpty else { return [] }
        func match(_ text: String) -> Bool {
            let t = fold(text)
            return words.allSatisfy { t.contains($0) }
        }
        var out: [SearchHit] = []
        for t in Tool.allCases where match(t.title + " " + t.subtitle + " " + t.keywords + " " + t.group.title) {
            out.append(SearchHit(id: "t-" + t.rawValue, kind: "Mjet", symbol: t.symbol, title: t.title,
                                 subtitle: t.subtitle) { DeckNav.open(t) })
        }
        for f in GuideItem.all where match(f.title + " " + f.text) {
            out.append(SearchHit(id: "g-" + f.id, kind: "Veçori", symbol: f.symbol, title: f.title,
                                 subtitle: f.text) { f.go() })
        }
        for p in conn.profiles {
            if match(p.name + " profil") {
                out.append(SearchHit(id: "p-" + p.id, kind: "Profil", symbol: p.symbol ?? "square.grid.2x2",
                                     title: p.name, subtitle: "Kalo te ky profil") { conn.selectProfileManually(p.id) })
            }
            for page in p.pages {
                for b in page.buttons.compactMap({ $0 }) where match(b.label) {
                    out.append(SearchHit(id: "b-" + b.id, kind: "Shtyp", symbol: b.symbol ?? "circle.grid.2x2",
                                         title: b.label, subtitle: "\(p.name) › \(page.name)") {
                        conn.buttonEvent(b, profile: p, down: true)
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                            conn.buttonEvent(b, profile: p, down: false)
                        }
                    })
                }
            }
        }
        for f in conn.paths where match(f.name + " " + f.path + " folder dosje") {
            out.append(SearchHit(id: "f-" + f.id, kind: "Folder", symbol: "folder.fill", title: f.name,
                                 subtitle: f.path) { conn.revealPath(f.id) })
        }
        for s in conn.sites where match(s.name + " " + s.url + " web faqe") {
            out.append(SearchHit(id: "s-" + s.id, kind: "Web", symbol: "globe", title: s.name,
                                 subtitle: s.url) { conn.openSite(s.id) })
        }
        for b in conn.brands where match(b.name + " brend logo") {
            out.append(SearchHit(id: "br-" + b.id, kind: "Brend", symbol: "paintpalette.fill", title: b.name,
                                 subtitle: "Hap Brendet") { DeckNav.open(.brands) })
        }
        return Array(out.prefix(60))
    }

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").foregroundColor(Theme.textDim)
                    TextField("Kërko: youtube, versione, logo, folder, një buton…", text: $q)
                        .font(.system(size: 18))
                        .disableAutocorrection(true)
                        .autocapitalization(.none)
                    if !q.isEmpty {
                        Button { q = "" } label: { Image(systemName: "xmark.circle.fill").foregroundColor(Theme.textDim) }
                    }
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 14).fill(Theme.raised))
                .padding(16)

                List {
                    if q.isEmpty {
                        Text("Shkruaj një fjalë. Gjen mjetet, veçoritë, butonat e deck-ut (dhe i shtyp), folderat, faqet e internetit dhe brendet.")
                            .font(.system(size: 13)).foregroundColor(Theme.textDim)
                    } else if hits.isEmpty {
                        Text("Asgjë për “\(q)”.").foregroundColor(Theme.textDim)
                    }
                    ForEach(hits) { h in
                        Button {
                            dismiss()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { h.action() }
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: Symbols.valid(h.symbol) ?? "circle")
                                    .font(.system(size: 16, weight: .semibold))
                                    .frame(width: 34, height: 34)
                                    .background(RoundedRectangle(cornerRadius: 9).fill(Theme.raised))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(h.title).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                                    Text(h.subtitle).font(.system(size: 12)).foregroundColor(Theme.textDim).lineLimit(1)
                                }
                                Spacer()
                                Text(h.kind).font(.system(size: 11, weight: .bold)).foregroundColor(Theme.accent)
                            }
                        }
                    }
                }
                .listStyle(.plain)
            }
            .navigationTitle("Kërko")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Mbyll") { dismiss() } } }
        }
        .navigationViewStyle(.stack)
        .onAppear {
            conn.requestPaths()
            conn.requestSites()
        }
    }
}

// MARK: - "Çfarë mund të bëj?"

struct GuideItem: Identifiable {
    let id: String
    let symbol: String
    let title: String
    let text: String
    let section: String
    let isNew: Bool
    let go: () -> Void

    static let all: [GuideItem] = [
        GuideItem(id: "search", symbol: "magnifyingglass", title: "Kërko gjithçka",
                  text: "Shkruaj një fjalë dhe gjen mjetet, butonat, folderat, faqet dhe brendet.",
                  section: "Bazat", isNew: true) { DeckNav.search.post() },
        GuideItem(id: "profiles", symbol: "rectangle.stack.fill", title: "Programet sipër",
                  text: "Shiriti sipër: prek Premiere, After Effects, DaVinci… ⚡ = ndërrohet vetë (AUTO).",
                  section: "Bazat", isNew: false) { DeckNav.profiles.post() },
        GuideItem(id: "programs", symbol: "square.grid.2x2.fill", title: "Programet (doku poshtë)",
                  text: "Hap ose sill përpara çdo program të PC-së me një prekje.",
                  section: "Bazat", isNew: false) { DeckNav.programs.post() },
        GuideItem(id: "folders", symbol: "folder.fill", title: "Folders (doku poshtë)",
                  text: "Dosjet e tua: shkruan rrugën aty ku je ose e hap dosjen.",
                  section: "Bazat", isNew: false) { DeckNav.folders.post() },
        GuideItem(id: "sites", symbol: "globe", title: "Web (doku poshtë)",
                  text: "Faqet e tua të internetit, hapen në Chrome.",
                  section: "Bazat", isNew: false) { DeckNav.web.post() },
        GuideItem(id: "jog", symbol: "dial.medium.fill", title: "Rrota",
                  text: "Kuadër pas kuadri, zoom, dhe në After Effects: Scale, Rotation, Opacity, Pozicion.",
                  section: "Montazh", isNew: false) { DeckNav.jog.post() },
        GuideItem(id: "savedProjects", symbol: "folder.badge.gearshape", title: "Projektet: numrat → render",
                  text: "Projekt i ruajtur: ndrysho numrin te nest-i, render 1 version për numër, pastaj WeTransfer/YouTube – tani ose me orar. Edhe nga telefoni.",
                  section: "Dërgo", isNew: true) { DeckNav.savedProjects.post() },
        GuideItem(id: "lamp", symbol: "lightbulb.fill", title: "Llamba e render-it",
                  text: "Gjatë render-it ekrani mbushet me ngjyrë nga poshtë lart – e sheh nga larg. Jeshil = gati, e kuqe = dështoi. Prek “Render %” lart, ose ndizet vetë kur iPad-i pushon.",
                  section: "Dërgo", isNew: true) { DeckNav.lamp.post() },
        GuideItem(id: "explorer", symbol: "square.and.arrow.up.on.square.fill", title: "Dërgo nga Explorer",
                  text: "Zgjidh videot në File Explorer, pastaj një prekje: YouTube (linku në Teams ose kopjo) ose WeTransfer.",
                  section: "Dërgo", isNew: true) { DeckNav.explorer.post() },
        GuideItem(id: "versions", symbol: "square.stack.3d.down.right.fill", title: "Versione me tekst",
                  text: "E njëjta video në disa render-a, secili me tekst tjetër (p.sh. 4 numra telefoni).",
                  section: "Montazh", isNew: true) { DeckNav.versions.post() },
        GuideItem(id: "cuts", symbol: "scissors", title: "Hiq pjesë nga komenti",
                  text: "Ngjit “1;31-1;45 hjeke / 3;02-3;47 hjeke” dhe Premiere i heq nga të gjitha track-et.",
                  section: "Montazh", isNew: true) { DeckNav.cuts.post() },
        GuideItem(id: "macro", symbol: "record.circle", title: "Makro ⏺",
                  text: "Regjistro disa veprime në PC dhe bëji një buton. Butoni ⏺ sipër faqeve.",
                  section: "Montazh", isNew: true) { },
        GuideItem(id: "focus", symbol: "scope", title: "Fokus ◎",
                  text: "Vetëm 6 butonat që përdor më shumë, shumë të mëdhenj.",
                  section: "Montazh", isNew: true) { DeckNav.focus.post() },
        GuideItem(id: "render", symbol: "film", title: "Njoftimi i render-it",
                  text: "Kur mbaron render-i del njoftimi me konfeti, pastaj: Ngarko në YouTube → dërgo linkun në Teams.",
                  section: "Dërgo", isNew: false) { },
        GuideItem(id: "youtube", symbol: "play.rectangle.fill", title: "YouTube + Teams",
                  text: "Ngarko videon në Chrome-in tënd dhe dërgoja linkun kolegëve në Teams.",
                  section: "Dërgo", isNew: true) { DeckNav.open(.downloads) },
        GuideItem(id: "live", symbol: "gauge.medium", title: "Butona live dhe të mëdhenj",
                  text: "Te editori në PC: madhësia 2×1/2×2, “Shfaq live” (ora, timecode, render…), foto e vet, drita LED.",
                  section: "Pamja", isNew: true) { },
        GuideItem(id: "appearance", symbol: "paintbrush.fill", title: "Pamja",
                  text: "Tema (Studio, Xham, OLED, Neon, Brendi), efektet, ekrani kur s'e përdor.",
                  section: "Pamja", isNew: false) { DeckNav.appearance.post() },
    ]
}

struct GuideSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var prefs = ToolPrefs.shared
    @AppStorage("usbdeck.guideSeen") private var guideSeen = false

    private let sections = ["Bazat", "Montazh", "Dërgo", "Pamja"]

    var body: some View {
        NavigationView {
            List {
                if !prefs.neverUsed.isEmpty {
                    Section {
                        Text("Këto mjete s'i ke hapur asnjëherë: " + prefs.neverUsed.map { $0.title }.joined(separator: ", ") + ".")
                            .font(.system(size: 14))
                        Button("Fshihi të gjitha") { prefs.neverUsed.forEach { prefs.setHidden($0, true) } }
                    } header: { Text("Sugjerim") }
                }

                ForEach(sections, id: \.self) { sec in
                    Section {
                        ForEach(GuideItem.all.filter { $0.section == sec }) { item in
                            row(item)
                        }
                    } header: { Text(sec) }
                }

                Section {
                    ForEach(ToolGroup.allCases) { g in
                        ForEach(g.tools, id: \.self) { t in
                            HStack(spacing: 12) {
                                Image(systemName: Symbols.valid(t.symbol) ?? "circle")
                                    .frame(width: 26)
                                    .foregroundColor(g.color)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(t.title).font(.system(size: 15, weight: .semibold))
                                    Text(t.subtitle).font(.system(size: 12)).foregroundColor(Theme.textDim)
                                }
                                Spacer()
                                Button("Hap") { go { DeckNav.open(t) } }
                                    .buttonStyle(.borderless)
                                    .disabled(prefs.isHidden(t))
                                Toggle("", isOn: Binding(get: { !prefs.isHidden(t) },
                                                         set: { prefs.setHidden(t, !$0) }))
                                    .labelsHidden()
                            }
                        }
                    }
                } header: {
                    Text("Mjetet – fik ato që s'i përdor")
                } footer: {
                    Text("Mjetet e fikura nuk dalin në sidebar. I ndez përsëri këtu kur të duash.")
                }
            }
            .navigationTitle("Çfarë mund të bëj?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Mbyll") { dismiss() } } }
        }
        .navigationViewStyle(.stack)
        .onDisappear { guideSeen = true }
    }

    private func go(_ action: @escaping () -> Void) {
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { action() }
    }

    private func row(_ item: GuideItem) -> some View {
        HStack(spacing: 12) {
            Image(systemName: Symbols.valid(item.symbol) ?? "circle")
                .font(.system(size: 16, weight: .semibold))
                .frame(width: 34, height: 34)
                .background(RoundedRectangle(cornerRadius: 9).fill(Theme.raised))
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(item.title).font(.system(size: 15, weight: .bold))
                    if item.isNew && !guideSeen {
                        Text("E RE").font(.system(size: 9, weight: .heavy))
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Capsule().fill(Theme.accent))
                    }
                }
                Text(item.text).font(.system(size: 12)).foregroundColor(Theme.textDim)
            }
            Spacer()
            Button("Provoje") { go(item.go) }
                .buttonStyle(.borderless)
                .font(.system(size: 13, weight: .bold))
        }
        .padding(.vertical, 2)
    }
}
