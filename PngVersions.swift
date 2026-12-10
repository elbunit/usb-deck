import SwiftUI

// MARK: - Messages

struct PngProject: Decodable, Identifiable, Equatable {
    let id: String
    let name: String
    let final_seq: String?
    let count: Int?
    let suffixes: [String]?
}

struct PngStatus: Decodable, Equatable {
    let state: String?
    let name: String?
    let text: String?
    let index: Int?
    let total: Int?
    let done: Int?
    let files: [String]?
}

extension PngStatus {
    var running: Bool { ["opening", "swap", "render"].contains(state ?? "") }
    var ready: Bool { state == "ready" }
}

struct PngProjectsMessage: Decodable, Equatable {
    let items: [PngProject]
    let busy: Bool?
    let status: PngStatus?
}

// MARK: - List

struct PngSheet: View {
    @EnvironmentObject var conn: Connection
    @Environment(\.presentationMode) private var presentation

    var body: some View {
        NavigationView {
            Form {
                if let st = conn.pngStatus, st.state != nil, st.state != "ready" {
                    Section(header: Text("Tani")) {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(st.name ?? "").font(.system(size: 15, weight: .bold))
                                Spacer()
                                if st.running { Button("Ndalo") { conn.pngStop() }.foregroundColor(.orange) }
                            }
                            Text(st.text ?? "").font(.system(size: 13)).foregroundColor(.secondary)
                            if st.running, let total = st.total, total > 0 {
                                ProgressView(value: Double(st.done ?? 0), total: Double(total))
                            }
                        }
                    }
                }
                if let msg = conn.pngProjects {
                    if msg.items.isEmpty {
                        Section(footer: Text("Në PC: hap nest-in, zgjidh klipin PNG të numrit, pastaj editori › 🔢 Numrat PNG › “+ Shto”.")) {
                            Label("Asnjë projekt PNG", systemImage: "number.square")
                        }
                    } else {
                        Section(header: Text("Projektet")) {
                            ForEach(msg.items) { p in
                                NavigationLink(destination: PngRunView(project: p).environmentObject(conn)) {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(p.name).font(.system(size: 16, weight: .semibold))
                                        Text("\(p.count ?? 0) numra · \(p.final_seq ?? "")")
                                            .font(.system(size: 12)).foregroundColor(.secondary)
                                    }
                                }
                            }
                        }
                    }
                } else {
                    Section { ProgressView() }
                }
            }
            .navigationTitle("🔢 Numrat PNG")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Mbyll") { presentation.wrappedValue.dismiss() } }
                ToolbarItem(placement: .primaryAction) { Button { conn.pngList() } label: { Image(systemName: "arrow.clockwise") } }
            }
        }
        .navigationViewStyle(.stack)
        .preferredColorScheme(.dark)
        .onAppear { conn.pngList(); conn.wtInfoRequest() }
    }
}

struct PngRunView: View {
    @EnvironmentObject var conn: Connection
    @Environment(\.presentationMode) private var presentation
    let project: PngProject
    @State private var base = ""

    var body: some View {
        Form {
            Section(header: Text("Emri bazë i skedarëve"),
                    footer: Text("Prapashtesat \((project.suffixes ?? []).joined(separator: ", ")) shtohen vetë për çdo numër.")) {
                TextField(project.name, text: $base)
            }
            Section(footer: Text("Premiere hap projektin, ndërron PNG-në për çdo numër dhe renderon “\(project.final_seq ?? "")” me radhë. Në fund të pyes për WeTransfer. PC-ja mund të jetë e kyçur.")) {
                Button {
                    conn.pngStart(project.id, name: base.trimmingCharacters(in: .whitespaces))
                    presentation.wrappedValue.dismiss()
                } label: {
                    Label("Fillo render-in · \(project.count ?? 0) numra", systemImage: "play.fill").font(.headline)
                }
                .disabled(conn.pngStatus?.running ?? false)
            }
        }
        .navigationTitle(project.name)
        .onAppear { if base.isEmpty { base = project.name } }
    }
}

// MARK: - Delivery prompt when ready

struct PngDeliverSheet: View {
    @EnvironmentObject var conn: Connection
    let status: PngStatus
    let onClose: () -> Void

    private var shortcuts: [String] { (conn.wtInfo?.shortcuts ?? []).map(\.name) }

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("\(status.done ?? 0) versione gati ✓")) {
                    ForEach(status.files ?? [], id: \.self) { f in
                        Text("🎬 " + f).font(.system(size: 13))
                    }
                }
                Section(header: Text("Dërgo me WeTransfer")) {
                    Button { conn.pngDeliver("rules"); onClose() } label: {
                        Label("Sipas rregullave (secili te stacioni)", systemImage: "paperplane.fill")
                    }
                    ForEach(shortcuts, id: \.self) { n in
                        Button { conn.pngDeliver("shortcut", shortcut: n); onClose() } label: {
                            Label("👤 " + n, systemImage: "paperplane")
                        }
                    }
                }
                Section {
                    Button { conn.pngDeliver("youtube"); onClose() } label: { Label("Ngarko në YouTube", systemImage: "play.rectangle") }
                    Button(role: .cancel) { conn.pngDeliver("none"); onClose() } label: { Text("Jo, lëri vetëm të renderuara") }
                }
            }
            .navigationTitle("Versionet gati")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Mbyll") { conn.pngDeliver("none"); onClose() } } }
        }
        .navigationViewStyle(.stack)
        .preferredColorScheme(.dark)
    }
}

struct PngCard: View {
    @EnvironmentObject var conn: Connection
    let status: PngStatus

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: status.running ? "number.square.fill" : (status.state == "failed" ? "exclamationmark.triangle.fill" : "checkmark.circle.fill"))
                .foregroundColor(status.state == "failed" ? .orange : (status.running ? Theme.accent : Theme.ok))
                .font(.system(size: 20))
            VStack(alignment: .leading, spacing: 4) {
                Text("🔢 " + (status.name ?? "")).font(.system(size: 12, weight: .bold)).lineLimit(1)
                Text(status.text ?? "").font(.system(size: 11)).foregroundColor(Theme.textDim).lineLimit(2)
                    .frame(maxWidth: 260, alignment: .leading)
                if status.running, let total = status.total, total > 0 {
                    ProgressView(value: Double(status.done ?? 0), total: Double(total)).frame(width: 220)
                }
            }
            Button { if status.running { conn.pngStop() } else { conn.pngStatus = nil } } label: {
                Image(systemName: status.running ? "stop.circle" : "xmark.circle.fill").font(.system(size: 20)).foregroundColor(.secondary)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14).fill(Theme.panel))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.stroke))
        .shadow(color: .black.opacity(0.4), radius: 10)
        .foregroundColor(.white)
    }
}
