import SwiftUI

// MARK: - Reading the comment

/// One range to remove, e.g. "1;31-1;45 hjeke" -> 91 s … 105 s.
struct CutRange: Identifiable, Equatable {
    let id = UUID()
    let start: Double
    let end: Double
    let note: String
    var on = true

    var length: Double { end - start }
}

enum CutParser {
    /// Times like 1:31, 1;31, 1.31, 01:31, 0:01:31 and 00:01:31:12 (with frames).
    private static let time = #"(\d{1,2}(?:[:;.]\d{1,2}){1,3})"#
    private static let range = try! NSRegularExpression(
        pattern: time + #"\s*(?:-|–|—|deri|to|>)\s*"# + time, options: [.caseInsensitive])

    static func seconds(_ s: String, fps: Double) -> Double? {
        let parts = s.components(separatedBy: CharacterSet(charactersIn: ":;.,"))
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .compactMap { Double($0) }
        switch parts.count {
        case 2: return parts[0] * 60 + parts[1]                                  // m:ss
        case 3: return parts[0] * 3600 + parts[1] * 60 + parts[2]                // h:mm:ss
        case 4: return parts[0] * 3600 + parts[1] * 60 + parts[2] + parts[3] / max(fps, 1)   // h:mm:ss:ff
        default: return nil
        }
    }

    /// Every "from-to" in the text, in the order written. The rest of each line is the note.
    static func parse(_ text: String, fps: Double) -> [CutRange] {
        var out: [CutRange] = []
        let ns = text as NSString
        for m in range.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            guard let a = seconds(ns.substring(with: m.range(at: 1)), fps: fps),
                  let b = seconds(ns.substring(with: m.range(at: 2)), fps: fps), b > a else { continue }
            // the words right after the range, up to the next "/" or line break
            let after = ns.substring(from: m.range.location + m.range.length)
            let note = after.split(whereSeparator: { $0 == "/" || $0.isNewline }).first
                .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) } ?? ""
            out.append(CutRange(start: a, end: b, note: String(note.prefix(60))))
        }
        return out
    }

    static func label(_ s: Double) -> String {
        let t = Int(s.rounded())
        return t >= 3600 ? String(format: "%d:%02d:%02d", t / 3600, (t % 3600) / 60, t % 60)
                         : String(format: "%d:%02d", t / 60, t % 60)
    }
}

struct CutsResult: Decodable, Equatable {
    let ok: Bool
    let count: Int?
    let copy: String?
    let locked: Bool?
    let error: String?
}

// MARK: - Sheet

/// Paste the client's comment ("1;31-1;45 hjeke / 3;02-3;47 hjeke"), check the list,
/// and Premiere removes those parts from every track - the last one first.
struct CutsSheet: View {
    @EnvironmentObject var conn: Connection
    @EnvironmentObject var pp: PremiereModel
    @Environment(\.dismiss) private var dismiss

    @State private var text = ""
    @State private var ranges: [CutRange] = []
    @AppStorage("usbdeck.cutsBackup") private var backup = true
    @State private var confirm = false
    @State private var working = false

    private var chosen: [CutRange] { ranges.filter { $0.on } }
    private var total: Double { chosen.reduce(0) { $0 + $1.length } }
    private var overlaps: Bool {
        let s = chosen.sorted { $0.start < $1.start }
        return zip(s, s.dropFirst()).contains { $0.end > $1.start }
    }

    var body: some View {
        NavigationView {
            Form {
                Section {
                    TextEditor(text: $text)
                        .font(.system(size: 16, design: .monospaced))
                        .frame(minHeight: 110)
                        .onChange(of: text) { t in ranges = CutParser.parse(t, fps: pp.fps) }
                    Button {
                        if let s = UIPasteboard.general.string { text = s }
                    } label: { Label("Ngjit nga clipboard-i", systemImage: "doc.on.clipboard") }
                } header: {
                    Text("Komenti")
                } footer: {
                    Text("P.sh. “1;31-1;45 hjeke / 3;02-3;47 hjeke”. Kuptohen 1:31, 1;31, 1.31, 00:01:31 dhe 00:01:31:12.")
                }

                if !ranges.isEmpty {
                    Section {
                        ForEach($ranges) { $r in
                            HStack(spacing: 12) {
                                Toggle("", isOn: $r.on).labelsHidden()
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(CutParser.label(r.start)) → \(CutParser.label(r.end))")
                                        .font(.system(size: 17, weight: .bold, design: .monospaced))
                                    Text("\(String(format: "%.1f", r.length)) s" + (r.note.isEmpty ? "" : " · \(r.note)"))
                                        .font(.system(size: 12)).foregroundColor(Theme.textDim)
                                }
                                Spacer()
                                Button("Shiko") { conn.send(["type": "ppro_goto", "seconds": r.start]) }
                                    .buttonStyle(.borderless)
                            }
                            .opacity(r.on ? 1 : 0.45)
                        }
                    } header: {
                        Text("Pjesët që hiqen (\(chosen.count)) · gjithsej \(String(format: "%.1f", total)) s")
                    } footer: {
                        Text(overlaps ? "⚠ Disa pjesë mbivendosen – kontrollo kohët."
                                      : "“Shiko” e çon playhead-in te fillimi i pjesës, që ta kontrollosh para se ta heqësh.")
                    }

                    Section {
                        Toggle("Bëj kopje të sekuencës para (rekomandohet)", isOn: $backup)
                        Button {
                            confirm = true
                        } label: {
                            HStack {
                                if working { ProgressView().padding(.trailing, 6) }
                                Label("Hiq \(chosen.count) pjesë nga të gjitha track-et", systemImage: "scissors")
                                    .font(.system(size: 16, weight: .bold))
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .disabled(chosen.isEmpty || working || overlaps || pp.sequence == nil)
                    } footer: {
                        Text(pp.sequence == nil
                             ? "Hap sekuencën në Premiere (me panelin USB Deck të hapur)."
                             : "Hiqen nga e fundit te e para, që kohët e tjera të mos lëvizin. Kohët janë nga fillimi i videos (si në eksport).")
                    }
                }

                if let r = conn.cutsResult {
                    Section {
                        if r.ok {
                            Label("U hoqën \(r.count ?? 0) pjesë", systemImage: "checkmark.circle.fill")
                                .foregroundColor(Theme.ok)
                            if let c = r.copy, !c.isEmpty {
                                Text("Kopja e sigurisë: “\(c)” te projekti.").font(.system(size: 12)).foregroundColor(Theme.textDim)
                            }
                            if r.locked == true {
                                Text("⚠ Disa track-e ishin të kyçura (lock) dhe nuk u prekën.")
                                    .font(.system(size: 12)).foregroundColor(Theme.bad)
                            }
                        } else {
                            Label(r.error ?? "Nuk u krye", systemImage: "exclamationmark.triangle.fill")
                                .foregroundColor(Theme.bad)
                        }
                    }
                }
            }
            .navigationTitle("Hiq pjesë nga komenti")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Mbyll") { dismiss() } } }
            .alert(isPresented: $confirm) {
                Alert(title: Text("Hiq \(chosen.count) pjesë?"),
                      message: Text(chosen.sorted { $0.start > $1.start }
                        .map { "\(CutParser.label($0.start)) → \(CutParser.label($0.end))" }.joined(separator: "\n")
                        + (backup ? "\n\nPara kësaj bëhet kopje e sekuencës." : "")),
                      primaryButton: .destructive(Text("Hiqi")) { apply() },
                      secondaryButton: .cancel(Text("Anulo")))
            }
        }
        .navigationViewStyle(.stack)
        .onAppear { conn.cutsResult = nil }
        .onChange(of: conn.cutsResult) { _ in working = false }
    }

    private func apply() {
        working = true
        conn.cutsResult = nil
        conn.send(["type": "cuts_apply", "backup": backup,
                   "ranges": chosen.map { [$0.start, $0.end] }])
    }
}
