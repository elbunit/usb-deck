import SwiftUI

// MARK: - Messages

struct TextLayer: Decodable, Identifiable, Hashable {
    let track: Int
    let index: Int
    let name: String
    let text: String
    let selected: Bool?
    let start: Double?
    let end: Double?
    var id: String { "\(track)-\(index)" }
}

struct VersionsTargetsMessage: Decodable {
    let ok: Bool
    let error: String?
    let sequence: String?
    let items: [TextLayer]?
    let presets: [PproPreset]?
    let busy: Bool?
}

struct VersionsStatus: Decodable, Equatable {
    let state: String          // text | render | done | failed | cancelled
    let index: Int?
    let total: Int?
    let value: String?
    let file: String?
    let reason: String?
    let done: Int?
    let folder: String?
}

// MARK: - Sheet

/// Same sequence, several renders, a different text in each (e.g. 4 phone numbers).
struct VersionsSheet: View {
    @EnvironmentObject var conn: Connection
    @Environment(\.dismiss) private var dismiss

    @AppStorage("usbdeck.pproPreset") private var presetPath = ""
    @AppStorage("usbdeck.versionsPattern") private var pattern = "{sekuenca}_{teksti}"
    @State private var layerID: String?
    @State private var valuesText = ""
    @State private var range = 0

    private var targets: VersionsTargetsMessage? { conn.versionsTargets }
    private var layers: [TextLayer] {
        (targets?.items ?? []).sorted { ($0.selected == true ? 0 : 1, $0.track, $0.start ?? 0) <
                                        ($1.selected == true ? 0 : 1, $1.track, $1.start ?? 0) }
    }
    private var values: [String] {
        valuesText.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
    private var chosen: TextLayer? { layers.first { $0.id == layerID } ?? layers.first }
    private var running: Bool {
        guard let s = conn.versionsStatus else { return false }
        return s.state == "text" || s.state == "render"
    }

    var body: some View {
        NavigationView {
            Form {
                if let s = conn.versionsStatus {
                    statusSection(s)
                }

                if targets == nil {
                    Section { HStack { ProgressView(); Text("Po lexoj tekstet nga Premiere…").padding(.leading, 8) } }
                } else if let t = targets, !t.ok {
                    Section {
                        Label(t.error ?? "Premiere nuk u përgjigj", systemImage: "exclamationmark.triangle.fill")
                            .foregroundColor(Theme.bad)
                        Button("Provo përsëri") { reload() }
                    }
                } else {
                    Section {
                        if layers.isEmpty {
                            Text("Në këtë sekuencë nuk u gjet asnjë tekst. Krijo tekstin me mjetin T në Premiere dhe provo përsëri.")
                                .foregroundColor(Theme.textDim)
                        }
                        ForEach(layers) { l in
                            Button { layerID = l.id } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: (chosen?.id == l.id) ? "largecircle.fill.circle" : "circle")
                                        .foregroundColor(Theme.accent)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("“\(l.text)”").font(.system(size: 16, weight: .semibold)).lineLimit(1)
                                        Text("V\(l.track + 1) · \(l.name)\(l.selected == true ? " · i zgjedhur" : "")")
                                            .font(.system(size: 12)).foregroundColor(Theme.textDim)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    } header: {
                        Text("1 · Cili tekst ndryshon")
                    } footer: {
                        Text("Sekuenca: \(targets?.sequence ?? "–"). Layer-i i zgjedhur në timeline del i pari.")
                    }

                    Section {
                        TextEditor(text: $valuesText)
                            .font(.system(size: 16, design: .monospaced))
                            .frame(minHeight: 130)
                    } header: {
                        Text("2 · Vlerat – një për rresht (\(values.count))")
                    } footer: {
                        Text("Për secilin rresht bëhet një render, p.sh. 4 numra telefoni = 4 video.")
                    }

                    Section {
                        TextField("{sekuenca}_{teksti}", text: $pattern)
                            .font(.system(size: 15, design: .monospaced))
                            .autocapitalization(.none)
                            .disableAutocorrection(true)
                        if let first = values.first {
                            Text("p.sh. " + fileName(for: first, nr: 1))
                                .font(.system(size: 12)).foregroundColor(Theme.textDim)
                        }
                        Menu {
                            ForEach(targets?.presets ?? []) { p in
                                Button { presetPath = p.path } label: {
                                    Label(p.name, systemImage: p.user == true ? "person.fill" : "film")
                                }
                            }
                        } label: {
                            HStack {
                                Image(systemName: "slider.horizontal.3")
                                Text((targets?.presets ?? []).first { $0.path == presetPath }?.name ?? "Zgjidh preset-in…")
                                    .lineLimit(1)
                                Spacer()
                                Image(systemName: "chevron.down").font(.system(size: 11, weight: .bold))
                            }
                        }
                        Picker("Pjesa", selection: $range) {
                            Text("Gjithë sekuencën").tag(0)
                            Text("In → Out").tag(1)
                            Text("Work Area").tag(2)
                        }
                        .pickerStyle(.segmented)
                    } header: {
                        Text("3 · Emri i skedarëve dhe eksporti")
                    } footer: {
                        Text("{sekuenca} = emri i sekuencës · {teksti} = vlera · {nr} = 1, 2, 3… Ruhen te dosja e eksporteve. Render-at bëhen një nga një; në fund teksti kthehet si ishte.")
                    }

                    Section {
                        Button {
                            guard let l = chosen else { return }
                            conn.send(["type": "versions_start", "track": l.track, "index": l.index,
                                       "original": l.text, "values": values, "preset": presetPath,
                                       "pattern": pattern, "range": range])
                        } label: {
                            Label("Nis \(values.count) render-a", systemImage: "play.rectangle.on.rectangle.fill")
                                .font(.system(size: 16, weight: .bold))
                                .frame(maxWidth: .infinity)
                        }
                        .disabled(chosen == nil || values.isEmpty || presetPath.isEmpty || running)
                    }
                }
            }
            .navigationTitle("Versione me tekst")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Mbyll") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button { reload() } label: { Image(systemName: "arrow.clockwise") }
                }
            }
        }
        .navigationViewStyle(.stack)
        .onAppear { reload() }
    }

    private func reload() {
        conn.versionsTargets = nil
        conn.send(["type": "versions_targets"])
    }

    private func fileName(for value: String, nr: Int) -> String {
        pattern.replacingOccurrences(of: "{sekuenca}", with: targets?.sequence ?? "Sekuenca")
            .replacingOccurrences(of: "{teksti}", with: value)
            .replacingOccurrences(of: "{nr}", with: "\(nr)") + ".mp4"
    }

    @ViewBuilder private func statusSection(_ s: VersionsStatus) -> some View {
        Section {
            switch s.state {
            case "text", "render":
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        ProgressView()
                        Text("Versioni \(s.index ?? 0)/\(s.total ?? 0): \(s.value ?? "")")
                            .font(.system(size: 15, weight: .bold)).padding(.leading, 6)
                    }
                    Text(s.state == "text" ? "Po ndërroj tekstin në Premiere…" : "Po renderohet: \(s.file ?? "")")
                        .font(.system(size: 13)).foregroundColor(Theme.textDim)
                    ProgressView(value: Double(max((s.index ?? 1) - 1, 0)), total: Double(max(s.total ?? 1, 1)))
                }
                Button(role: .destructive) { conn.send(["type": "versions_stop"]) } label: {
                    Label("Ndalo pas këtij render-i", systemImage: "stop.fill")
                }
            case "done":
                Label("\(s.done ?? 0) versione gati", systemImage: "checkmark.circle.fill").foregroundColor(Theme.ok)
                if let f = s.folder { Text(f).font(.system(size: 12)).foregroundColor(Theme.textDim) }
            case "cancelled":
                Label("U ndal – \(s.done ?? 0)/\(s.total ?? 0) gati", systemImage: "stop.circle.fill")
            default:
                Label(s.reason ?? "Diçka nuk shkoi", systemImage: "exclamationmark.triangle.fill")
                    .foregroundColor(Theme.bad)
            }
        } header: { Text("Gjendja") }
    }
}
