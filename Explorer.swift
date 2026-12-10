import SwiftUI
import UIKit

// MARK: - Messages

struct ExplorerFile: Decodable, Hashable, Identifiable {
    let path: String
    let name: String
    let size: Int64?
    let video: Bool?
    var id: String { path }
}

struct ExplorerSelection: Decodable, Equatable {
    let folder: String
    let files: [ExplorerFile]
    let error: String?
}

struct WTRule: Decodable, Hashable {
    let label: String
    let suffix: String
    let emails: [String]
}

struct WTShortcut: Decodable, Hashable, Identifiable {
    let name: String
    let emails: [String]
    var id: String { name }
}

struct WTInfo: Decodable, Equatable {
    let available: Bool
    let app_dir: String?
    let busy: Bool?
    let browser: String?
    let rules: [WTRule]
    let shortcuts: [WTShortcut]
    let history: [String]
    var auto: Bool? = nil
}

/// One file to send (a finished render) – opens the same sheet without reading File Explorer.
struct SendFile: Identifiable {
    let path: String
    let name: String
    var id: String { path }
}

struct WTStatus: Decodable, Equatable {
    let state: String        // running | done | failed
    let line: String
    let count: Int?
}

struct YTLinks: Decodable, Identifiable {
    struct Item: Decodable, Hashable {
        let title: String
        let link: String
    }
    let links: [Item]
    let failed: [String]?
    var at = Date()
    var id: Date { at }
    enum CodingKeys: String, CodingKey { case links, failed }
}

private func sizeText(_ b: Int64?) -> String {
    guard let b = b, b > 0 else { return "" }
    let mb = Double(b) / 1_048_576
    return mb >= 1024 ? String(format: "%.1f GB", mb / 1024) : String(format: "%.0f MB", mb)
}

// MARK: - "Send from Explorer": the files selected on the PC → YouTube or WeTransfer

struct ExplorerSendSheet: View {
    @EnvironmentObject var conn: Connection
    var preset: SendFile? = nil                   // a finished render: no File Explorer, straight to WeTransfer
    @Environment(\.presentationMode) private var presentation
    @State private var target = 0                 // 0 = YouTube, 1 = WeTransfer
    @State private var off: Set<String> = []      // files switched off
    @State private var titles: [String: String] = [:]
    @State private var visibility = "unlisted"
    @State private var byRules = false
    @State private var picked: Set<String> = []
    @State private var typed = ""

    private var files: [ExplorerFile] { conn.explorerSel?.files ?? [] }
    private var chosen: [ExplorerFile] { files.filter { !off.contains($0.path) } }
    private var videos: [ExplorerFile] { chosen.filter { $0.video ?? false } }

    var body: some View {
        NavigationView {
            Form {
                filesSection
                if !files.isEmpty {
                    Section {
                        Picker("Ku", selection: $target) {
                            Label("YouTube", systemImage: "play.rectangle.fill").tag(0)
                            Label("WeTransfer", systemImage: "paperplane.fill").tag(1)
                        }
                        .pickerStyle(.segmented)
                    }
                    if target == 0 { youTubeSections } else { weTransferSections }
                }
            }
            .navigationTitle(preset == nil ? "Dërgo nga Explorer" : "Dorëzo render-in")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Mbyll") { close() } }
                ToolbarItem(placement: .primaryAction) {
                    if preset == nil {
                        Button { conn.explorerGet() } label: { Image(systemName: "arrow.clockwise") }
                    }
                }
            }
        }
        .navigationViewStyle(.stack)
        .preferredColorScheme(.dark)
        .onAppear {
            visibility = conn.ytVisibility
            if let p = preset {
                let video = ["mp4", "mov", "mxf", "m4v"].contains((p.path as NSString).pathExtension.lowercased())
                conn.explorerSel = ExplorerSelection(folder: (p.path as NSString).deletingLastPathComponent,
                                                     files: [ExplorerFile(path: p.path, name: p.name, size: nil, video: video)],
                                                     error: nil)
                conn.wtInfoRequest()
                DispatchQueue.main.async { target = 1 }
            } else {
                conn.explorerGet()
            }
        }
        .onChange(of: conn.explorerSel) { sel in
            off = []
            for f in sel?.files ?? [] where titles[f.path] == nil {
                titles[f.path] = (f.name as NSString).deletingPathExtension
            }
            // only documents / images selected → WeTransfer is the obvious choice
            if let s = sel, !s.files.isEmpty, !s.files.contains(where: { $0.video ?? false }) { target = 1 }
        }
    }

    private func close() { presentation.wrappedValue.dismiss() }

    // -- the selection --
    @ViewBuilder private var filesSection: some View {
        if let sel = conn.explorerSel {
            if sel.files.isEmpty {
                Section(footer: Text("Në PC: hap File Explorer, zgjidh skedarët (Ctrl+klik), pastaj prek ↻.")) {
                    Label(sel.error ?? "Asnjë skedar i zgjedhur", systemImage: "exclamationmark.triangle.fill")
                        .foregroundColor(.orange)
                    Button { conn.explorerGet() } label: { Label("Provo prapë", systemImage: "arrow.clockwise") }
                }
            } else {
                Section(header: Text("\(chosen.count) nga \(sel.files.count) skedarë të zgjedhur"),
                        footer: Text(sel.folder).lineLimit(1)) {
                    ForEach(sel.files) { f in fileRow(f) }
                }
            }
        } else {
            Section {
                HStack(spacing: 12) {
                    ProgressView()
                    Text("Po lexoj çfarë ke zgjedhur në File Explorer…").foregroundColor(.secondary)
                }
            }
        }
    }

    private func fileRow(_ f: ExplorerFile) -> some View {
        Button {
            if off.contains(f.path) { off.remove(f.path) } else { off.insert(f.path) }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: (f.video ?? false) ? "film" : "doc")
                    .foregroundColor((f.video ?? false) ? .red : .secondary)
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text(f.name).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                    Text(sizeText(f.size)).font(.system(size: 11)).foregroundColor(.secondary)
                }
                Spacer()
                Image(systemName: off.contains(f.path) ? "circle" : "checkmark.circle.fill")
                    .foregroundColor(off.contains(f.path) ? .secondary : Theme.accent)
                    .font(.system(size: 21))
            }
            .foregroundColor(.primary)
        }
    }

    // -- YouTube --
    @ViewBuilder private var youTubeSections: some View {
        Section(header: Text("Titujt në YouTube"),
                footer: Text(videos.count < chosen.count ? "Skedarët që s'janë video nuk ngarkohen në YouTube." : "")) {
            if videos.isEmpty {
                Text("Nuk ke zgjedhur asnjë video").foregroundColor(.secondary)
            }
            ForEach(videos) { f in
                TextField(f.name, text: Binding(get: { titles[f.path] ?? "" }, set: { titles[f.path] = $0 }))
            }
        }
        Section(header: Text("Dukshmëria")) {
            Picker("Dukshmëria", selection: $visibility) {
                Text("Unlisted").tag("unlisted")
                Text("Private").tag("private")
                Text("Publike").tag("public")
            }
            .pickerStyle(.segmented)
        }
        Section(footer: Text(videos.count > 1
                             ? "Ngarkohen njëra pas tjetrës në Chrome-in tënd. Kur të gjitha kanë linkun, të pyes: Teams apo vetëm kopjo."
                             : "Sapo YouTube jep linkun, të pyes: dërgoje në Teams apo vetëm kopjoje.")) {
            Button {
                let items = videos.map { f -> (path: String, title: String) in
                    let t = (titles[f.path] ?? "").trimmingCharacters(in: .whitespaces)
                    return (f.path, t.isEmpty ? (f.name as NSString).deletingPathExtension : t)
                }
                conn.ytBatch(items, visibility: visibility)
                close()
            } label: {
                Label(videos.count == 1 ? "Ngarko videon në YouTube" : "Ngarko \(videos.count) video në YouTube",
                      systemImage: "arrow.up.circle.fill").font(.headline)
            }
            .disabled(videos.isEmpty || (conn.ytJob.map { ["preparing", "opening", "uploading", "link"].contains($0.state) } ?? false))
        }
    }

    // -- WeTransfer (your own program) --
    private var emails: [String] {
        var out = Array(picked)
        for e in typed.replacingOccurrences(of: ";", with: ",").split(separator: ",") {
            let s = e.trimmingCharacters(in: .whitespaces)
            if s.contains("@"), !out.contains(s) { out.append(s) }
        }
        return out
    }

    @ViewBuilder private var weTransferSections: some View {
        if let info = conn.wtInfo, info.available {
            Section(footer: Text("Rregullat e programit tënd: fundi i emrit të skedarit vendos kujt i shkon.")) {
                Toggle("Sipas rregullave", isOn: $byRules)
                if byRules {
                    ForEach(info.rules, id: \.self) { r in
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(r.label)  ·  …\(r.suffix)").font(.system(size: 14, weight: .semibold))
                            Text(r.emails.joined(separator: ", ")).font(.system(size: 11)).foregroundColor(.secondary)
                        }
                    }
                }
            }
            if !byRules { recipientSections(info) }
            Section(footer: Text("Kur mbaron një render yti (.mp4/.mov) dhe emri përputhet me një rregull, p.sh. …_1 → ktv, MediaSender ia dërgon vetë, pa prekje. Renderat pa rregull të pyesin si zakonisht.")) {
                Toggle("Dorëzo vetë pas render-it", isOn: Binding(get: { info.auto ?? false },
                                                                  set: { conn.wtAuto($0) }))
            }
            Section(footer: Text(info.browser == "chrome"
                                 ? "Kujdes: programi yt e mbyll Chrome-in dhe e hap vetë për WeTransfer."
                                 : "MediaSender dërgon në sfond me \((info.browser ?? "brave").capitalized)-in (\(((info.app_dir ?? "") as NSString).lastPathComponent)). Pastaj skedarët shkojnë te “✓ Dërguar”.")) {
                Button {
                    conn.wtSend(chosen.map(\.path), rules: byRules, emails: emails)
                    close()
                } label: {
                    Label("Dërgo \(chosen.count) skedarë me WeTransfer", systemImage: "paperplane.fill").font(.headline)
                }
                .disabled(chosen.isEmpty || (!byRules && emails.isEmpty) || (conn.wtStatus?.state == "running"))
            }
        } else if conn.wtInfo != nil {
            Section(footer: Text("Pret programin te Desktop › wetransfer app › studio_moderna_qt.py.")) {
                Label("Programi WeTransfer nuk u gjet në PC", systemImage: "exclamationmark.triangle.fill")
                    .foregroundColor(.orange)
            }
        } else {
            Section { ProgressView() }
        }
    }

    @ViewBuilder private func recipientSections(_ info: WTInfo) -> some View {
        if !info.shortcuts.isEmpty {
            Section(header: Text("Kontaktet e shpejta")) {
                ForEach(info.shortcuts) { s in
                    pickRow(title: "👤 " + s.name, sub: s.emails.joined(separator: ", "),
                            on: s.emails.allSatisfy { picked.contains($0) }) {
                        if s.emails.allSatisfy({ picked.contains($0) }) {
                            s.emails.forEach { picked.remove($0) }
                        } else {
                            s.emails.forEach { picked.insert($0) }
                        }
                    }
                }
            }
        }
        if !info.history.isEmpty {
            Section(header: Text("Të fundit")) {
                ForEach(info.history.prefix(8), id: \.self) { e in
                    pickRow(title: e, sub: nil, on: picked.contains(e)) {
                        if picked.contains(e) { picked.remove(e) } else { picked.insert(e) }
                    }
                }
            }
        }
        Section(header: Text("Ose shkruaj email-in")) {
            TextField("emri@shembull.com, …", text: $typed)
                .keyboardType(.emailAddress)
                .autocapitalization(.none)
                .disableAutocorrection(true)
        }
    }

    private func pickRow(title: String, sub: String?, on: Bool, tap: @escaping () -> Void) -> some View {
        Button(action: tap) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 14, weight: .semibold))
                    if let sub = sub { Text(sub).font(.system(size: 11)).foregroundColor(.secondary).lineLimit(1) }
                }
                Spacer()
                Image(systemName: on ? "checkmark.circle.fill" : "circle")
                    .foregroundColor(on ? Theme.accent : .secondary)
                    .font(.system(size: 21))
            }
            .foregroundColor(.primary)
        }
    }
}

// MARK: - Several videos uploaded: Teams or just copy the links

struct ShareLinksSheet: View {
    @EnvironmentObject var conn: Connection
    let batch: YTLinks
    let onClose: () -> Void
    @State private var selected: Set<String> = []
    @State private var message = ""
    @State private var copied = false

    init(batch: YTLinks, onClose: @escaping () -> Void) {
        self.batch = batch
        self.onClose = onClose
    }

    private var allText: String { batch.links.map { "\($0.title): \($0.link)" }.joined(separator: "\n") }

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("\(batch.links.count) linqe gati ✓"),
                        footer: Text((batch.failed ?? []).isEmpty ? "" : "Dështuan: " + (batch.failed ?? []).joined(separator: ", "))) {
                    ForEach(batch.links, id: \.self) { l in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(l.title).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                            Text(l.link).font(.system(size: 12, design: .monospaced)).foregroundColor(.secondary)
                        }
                    }
                }
                Section(header: Text("Vetëm kopjo")) {
                    Button {
                        conn.copyToPC(allText)
                        UIPasteboard.general.string = allText
                        copied = true
                    } label: {
                        Label(copied ? "U kopjuan (PC + iPad)" : "Kopjo linqet në PC (Ctrl+V)", systemImage: "doc.on.doc.fill")
                    }
                }
                Section(header: Text("Mesazhi në Teams")) {
                    TextEditor(text: $message).frame(minHeight: 110).font(.system(size: 13))
                }
                Section(header: Text("Kujt t'ia dërgoj në Teams?")) {
                    ContactPicker(selected: $selected)
                }
                Section {
                    Button {
                        conn.teamsSend(Array(selected), link: batch.links.first?.link ?? "", title: "Videot", message: message)
                        onClose()
                    } label: {
                        Label(selected.isEmpty ? "Zgjidh kolegët" : "Dërgo te \(selected.count) në Teams",
                              systemImage: "paperplane.fill").font(.headline)
                    }
                    .disabled(selected.isEmpty || batch.links.isEmpty)
                }
            }
            .navigationTitle("Linqet e YouTube-it")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Mbyll") { onClose() } } }
        }
        .navigationViewStyle(.stack)
        .preferredColorScheme(.dark)
        .onAppear {
            conn.ytStatus()
            message = allText
        }
    }
}

/// The Teams colleagues as tick rows (shared by the share sheets).
struct ContactPicker: View {
    @EnvironmentObject var conn: Connection
    @Binding var selected: Set<String>

    var body: some View {
        if conn.contacts.isEmpty {
            Text("Shto kolegët te editori në PC › 👥 Kolegët.").foregroundColor(.secondary)
        }
        ForEach(conn.contacts) { c in
            Button {
                if selected.contains(c.email) { selected.remove(c.email) } else { selected.insert(c.email) }
            } label: {
                HStack(spacing: 12) {
                    Text(c.name + ((c.fav ?? false) ? " ⭐" : "")).font(.system(size: 15, weight: .semibold))
                    Spacer()
                    Image(systemName: selected.contains(c.email) ? "checkmark.circle.fill" : "circle")
                        .foregroundColor(selected.contains(c.email) ? Theme.accent : .secondary)
                        .font(.system(size: 22))
                }
                .foregroundColor(.primary)
            }
        }
    }
}

// MARK: - WeTransfer progress (bottom-left)

struct WeTransferCard: View {
    let status: WTStatus
    let onClose: () -> Void
    @EnvironmentObject var conn: Connection

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: status.state == "done" ? "checkmark.circle.fill"
                  : status.state == "failed" ? "exclamationmark.triangle.fill" : "paperplane.fill")
                .foregroundColor(status.state == "done" ? Theme.ok : status.state == "failed" ? .orange : Color(red: 0.3, green: 0.6, blue: 1))
                .font(.system(size: 20))
            VStack(alignment: .leading, spacing: 4) {
                Text(status.state == "running" ? "WeTransfer: po dërgoj \(status.count ?? 0) skedarë…"
                     : status.state == "done" ? "WeTransfer: u dërgua ✓" : "WeTransfer: dështoi")
                    .font(.system(size: 12, weight: .bold))
                Text(status.line).font(.system(size: 11)).foregroundColor(Theme.textDim).lineLimit(2)
                    .frame(maxWidth: 260, alignment: .leading)
                if status.state == "running" {
                    RenderBar(percent: nil, height: 5).frame(width: 220)
                }
            }
            Button {
                if status.state == "running" { conn.wtStop() }
                onClose()
            } label: {
                Image(systemName: status.state == "running" ? "stop.circle" : "xmark.circle.fill")
                    .font(.system(size: 20)).foregroundColor(.secondary)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14).fill(Theme.panel))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.stroke))
        .shadow(color: .black.opacity(0.4), radius: 10)
        .foregroundColor(.white)
        .onAppear(perform: autoHide)
        .onChange(of: status) { _ in autoHide() }
    }

    private func autoHide() {
        guard status.state != "running" else { return }
        let s = status
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) {
            if conn.wtStatus == s { conn.wtStatus = nil }
        }
    }
}
