import SwiftUI

// MARK: - Messages

struct SavedProject: Decodable, Identifiable, Equatable {
    let id: String
    let name: String
    let final_seq: String?
    let numbers: [String]
    let suffixes: [String]?
}

struct NamedItem: Decodable, Hashable {
    let name: String
}

struct ScheduledItem: Decodable, Hashable, Identifiable {
    let id: String
    let label: String
    let at: String
    let mode: String
    let count: Int?
}

struct PJobStatus: Decodable, Equatable {
    let state: String?
    let name: String?
    let text: String?
    let index: Int?
    let total: Int?
    let done: Int?
}

struct SavedProjectsMessage: Decodable, Equatable {
    let items: [SavedProject]
    let busy: Bool?
    let status: PJobStatus?
    let scheduled: [ScheduledItem]?
    let shortcuts: [NamedItem]?

    static func == (a: SavedProjectsMessage, b: SavedProjectsMessage) -> Bool {
        a.items == b.items && a.busy == b.busy && a.status == b.status && a.scheduled == b.scheduled
    }
}

extension PJobStatus {
    var running: Bool { ["opening", "text", "render"].contains(state ?? "") }
}

// MARK: - The list

/// Saved projects (set up in the editor › 🗂 Projektet): numbers → one render per number → delivery.
struct ProjectsSheet: View {
    @EnvironmentObject var conn: Connection
    @Environment(\.presentationMode) private var presentation

    var body: some View {
        NavigationView {
            Form {
                if let st = conn.pjob, st.state != nil {
                    Section(header: Text("Tani")) { PJobRow(status: st) }
                }
                if let msg = conn.savedProjects {
                    if msg.items.isEmpty {
                        Section(footer: Text("Në PC: hap projektin në Premiere, hap nest-in ku është numri, zgjidh layer-in e tekstit, pastaj editori › 🗂 Projektet › “+ Shto projektin e hapur”.")) {
                            Label("Asnjë projekt i ruajtur", systemImage: "tray")
                        }
                    } else {
                        Section(header: Text("Projektet")) {
                            ForEach(msg.items) { p in
                                NavigationLink(destination: ProjectRunView(project: p).environmentObject(conn)) {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(p.name).font(.system(size: 16, weight: .semibold))
                                        Text("\(p.numbers.count) numra · \(p.final_seq ?? "")")
                                            .font(.system(size: 12)).foregroundColor(.secondary)
                                    }
                                }
                            }
                        }
                    }
                    if let sch = msg.scheduled, !sch.isEmpty {
                        Section(header: Text("🕒 Të planifikuara")) {
                            ForEach(sch) { s in
                                Text("\(s.label) – \(s.mode) \(s.at)").font(.system(size: 13))
                            }
                        }
                    }
                } else {
                    Section { ProgressView() }
                }
            }
            .navigationTitle("🗂 Projektet")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Mbyll") { presentation.wrappedValue.dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button { conn.pjobList() } label: { Image(systemName: "arrow.clockwise") }
                }
            }
        }
        .navigationViewStyle(.stack)
        .preferredColorScheme(.dark)
        .onAppear {
            conn.pjobList()
            conn.wtInfoRequest()
        }
    }
}

struct PJobRow: View {
    @EnvironmentObject var conn: Connection
    let status: PJobStatus

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(status.name ?? "").font(.system(size: 15, weight: .bold))
                Spacer()
                if status.running {
                    Button("Ndalo") { conn.pjobStop() }.foregroundColor(.orange)
                }
            }
            Text(status.text ?? "").font(.system(size: 13)).foregroundColor(.secondary)
            if status.running, let total = status.total, total > 0 {
                ProgressView(value: Double(status.done ?? 0), total: Double(total))
            }
        }
    }
}

// MARK: - One project: numbers, delivery, when

struct ProjectRunView: View {
    @EnvironmentObject var conn: Connection
    @Environment(\.presentationMode) private var presentation
    let project: SavedProject

    @State private var numbers: [String] = []
    @State private var mode = "rules"
    @State private var shortcut = ""
    @State private var later = false
    @State private var at = Date().addingTimeInterval(3600)

    private var shortcuts: [String] { (conn.savedProjects?.shortcuts ?? []).map(\.name) }

    var body: some View {
        Form {
            Section(header: Text("Numrat – një version për secilin"),
                    footer: Text("Ndryshimet ruhen për herën tjetër. Prapashtesa i jep emrin skedarit, që rregullat e MediaSender ta dërgojnë te stacioni i duhur.")) {
                ForEach(numbers.indices, id: \.self) { i in
                    HStack {
                        TextField("044 123 456", text: Binding(get: { i < numbers.count ? numbers[i] : "" },
                                                               set: { if i < numbers.count { numbers[i] = $0 } }))
                            .keyboardType(.numbersAndPunctuation)
                        if let s = project.suffixes, i < s.count, !s[i].isEmpty {
                            Text(project.name + s[i]).font(.system(size: 11)).foregroundColor(.secondary).lineLimit(1)
                        }
                    }
                }
            }
            Section(header: Text("Pasi të jenë gati")) {
                Picker("Dërgimi", selection: $mode) {
                    Text("Vetëm render").tag("none")
                    Text("WeTransfer sipas rregullave").tag("rules")
                    if !shortcuts.isEmpty { Text("WeTransfer te një kontakt").tag("shortcut") }
                    Text("YouTube (linqet → Teams)").tag("youtube")
                }
                if mode == "shortcut" {
                    Picker("Kontakti", selection: $shortcut) {
                        ForEach(shortcuts, id: \.self) { Text("👤 " + $0).tag($0) }
                    }
                }
                if mode != "none" {
                    Toggle("Dërgoje më vonë", isOn: $later)
                    if later {
                        DatePicker("Kur", selection: $at, in: Date()..., displayedComponents: [.date, .hourAndMinute])
                    }
                }
            }
            Section(footer: Text(footer)) {
                Button {
                    conn.pjobStart(project.id, numbers: numbers, mode: mode, shortcut: shortcut,
                                   at: (mode != "none" && later) ? at.timeIntervalSince1970 : 0)
                    presentation.wrappedValue.dismiss()
                } label: {
                    Label("Fillo · \(numbers.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.count) versione",
                          systemImage: "play.fill").font(.headline)
                }
                .disabled((conn.pjob?.running ?? false) || numbers.allSatisfy { $0.trimmingCharacters(in: .whitespaces).isEmpty }
                          || (mode == "shortcut" && shortcut.isEmpty))
            }
        }
        .navigationTitle(project.name)
        .onAppear {
            numbers = project.numbers
            if shortcut.isEmpty { shortcut = shortcuts.first ?? "" }
        }
    }

    private var footer: String {
        "Premiere hap projektin (edhe nëse s'është hapur), vendos numrin te nest-i dhe renderon “\(project.final_seq ?? "")” – njëri pas tjetrit. PC-ja mund të jetë e kyçur."
    }
}

// MARK: - Small card while a project renders (bottom-left)

struct PJobCard: View {
    @EnvironmentObject var conn: Connection
    let status: PJobStatus

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: status.running ? "film.stack" : (status.state == "failed" ? "exclamationmark.triangle.fill" : "checkmark.circle.fill"))
                .foregroundColor(status.state == "failed" ? .orange : (status.running ? Theme.accent : Theme.ok))
                .font(.system(size: 20))
            VStack(alignment: .leading, spacing: 4) {
                Text("🗂 " + (status.name ?? "")).font(.system(size: 12, weight: .bold)).lineLimit(1)
                Text(status.text ?? "").font(.system(size: 11)).foregroundColor(Theme.textDim).lineLimit(2)
                    .frame(maxWidth: 260, alignment: .leading)
                if status.running, let total = status.total, total > 0 {
                    ProgressView(value: Double(status.done ?? 0), total: Double(total)).frame(width: 220)
                }
            }
            Button {
                if status.running { conn.pjobStop() } else { conn.pjob = nil }
            } label: {
                Image(systemName: status.running ? "stop.circle" : "xmark.circle.fill")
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
        guard !status.running, status.state != "failed" else { return }
        let s = status
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) {
            if conn.pjob == s { conn.pjob = nil }
        }
    }
}
