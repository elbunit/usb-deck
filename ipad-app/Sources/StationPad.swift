import SwiftUI

/// One-tap delivery pad: big buttons for each station (MediaSender contact) and a "by rules"
/// button. Tap one and the given render is sent there with WeTransfer right away. Progress
/// shows through the usual WeTransfer card.
struct StationPad: View {
    @EnvironmentObject var conn: Connection
    @Environment(\.dismiss) private var dismiss
    let file: SendFile

    private var shortcuts: [WTShortcut] { conn.wtInfo?.shortcuts ?? [] }

    /// The MediaSender rule whose suffix matches this file name, if any.
    private var ruleLabel: String? {
        guard let rules = conn.wtInfo?.rules else { return nil }
        let stem = (file.name as NSString).deletingPathExtension.lowercased()
        return rules.first(where: { !$0.suffix.isEmpty && stem.hasSuffix($0.suffix.lowercased()) })?.label
    }

    private let cols = [GridItem(.adaptive(minimum: 150), spacing: 14)]

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Label(file.name, systemImage: "film")
                        .font(.headline).lineLimit(2)

                    if conn.wtInfo == nil {
                        ProgressView("Po marr stacionet…").padding(.vertical, 24)
                    } else {
                        LazyVGrid(columns: cols, spacing: 14) {
                            bigButton(title: "Sipas rregullave",
                                      subtitle: ruleLabel ?? "auto sipas emrit",
                                      systemImage: "wand.and.stars", tint: .purple) {
                                conn.wtSend([file.path], rules: true, emails: [])
                                dismiss()
                            }
                            ForEach(shortcuts) { s in
                                bigButton(title: s.name,
                                          subtitle: "\(s.emails.count) adresa",
                                          systemImage: "paperplane.fill", tint: .blue) {
                                    conn.wtSend([file.path], rules: false, emails: s.emails)
                                    dismiss()
                                }
                            }
                        }
                        if shortcuts.isEmpty {
                            Text("S'ka ende stacione te MediaSender. Shtoji në programin WeTransfer "
                                 + "(MediaSender) dhe do shfaqen këtu si butona.")
                                .font(.footnote).foregroundColor(.secondary)
                        }
                        if conn.wtStatus?.state == "running" {
                            Text("Një dërgim është në vijim…").font(.caption).foregroundColor(.secondary)
                        }
                    }
                }
                .padding()
            }
            .navigationTitle("Dërgo te stacioni")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Mbyll") { dismiss() } }
            }
            .onAppear { if conn.wtInfo == nil { conn.wtInfoRequest() } }
        }
        .navigationViewStyle(.stack)
    }

    @ViewBuilder
    private func bigButton(title: String, subtitle: String, systemImage: String,
                           tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: systemImage).font(.system(size: 30, weight: .semibold))
                Text(title).font(.headline).multilineTextAlignment(.center).lineLimit(2)
                Text(subtitle).font(.caption).opacity(0.8).lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 112)
            .padding(.vertical, 14)
            .background(tint.opacity(0.22))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(tint.opacity(0.55), lineWidth: 1))
            .foregroundColor(.primary)
            .clipShape(RoundedRectangle(cornerRadius: 16))
        }
        .disabled(conn.wtStatus?.state == "running")
    }
}
