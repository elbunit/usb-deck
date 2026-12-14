import SwiftUI

/// Result of a one-tap agent action (used only to surface a toast on the iPad).
struct AgentResultMessage: Decodable { let ok: Bool?; let text: String? }

private struct ControlAction: Identifiable {
    let id = UUID()
    let title: String
    let system: String
    let tint: Color
    let cmd: [String: Any]
    let confirm: String?        // non-nil → ask before running
}

/// A grid of big one-tap buttons that command the PC through the agent (lock, screen off,
/// clear cache, audio, open apps, power). Mirrors the Telegram control panel.
struct ControlPanel: View {
    @EnvironmentObject var conn: Connection
    @Environment(\.dismiss) private var dismiss
    @State private var pending: ControlAction?

    private let cols = [GridItem(.adaptive(minimum: 150), spacing: 14)]

    private var actions: [ControlAction] {
        [
            ControlAction(title: "Kyç PC-në", system: "lock.fill", tint: .blue,
                          cmd: ["cmd": "lock"], confirm: nil),
            ControlAction(title: "Fik ekranin", system: "display", tint: .blue,
                          cmd: ["cmd": "monitors_off"], confirm: nil),
            ControlAction(title: "Pastro cache", system: "trash", tint: .teal,
                          cmd: ["cmd": "clear_cache"], confirm: nil),
            ControlAction(title: "Ngarkesa", system: "gauge", tint: .teal,
                          cmd: ["cmd": "pc_load"], confirm: nil),
            ControlAction(title: "Hesht", system: "speaker.slash.fill", tint: .indigo,
                          cmd: ["cmd": "audio", "action": "mute"], confirm: nil),
            ControlAction(title: "Volumi +", system: "speaker.wave.2.fill", tint: .indigo,
                          cmd: ["cmd": "audio", "action": "up"], confirm: nil),
            ControlAction(title: "Volumi −", system: "speaker.wave.1.fill", tint: .indigo,
                          cmd: ["cmd": "audio", "action": "down"], confirm: nil),
            ControlAction(title: "Hap Premiere", system: "film", tint: .purple,
                          cmd: ["cmd": "open_app", "q": "premiere"], confirm: nil),
            ControlAction(title: "Hap After Effects", system: "sparkles", tint: .purple,
                          cmd: ["cmd": "open_app", "q": "after effects"], confirm: nil),
            ControlAction(title: "Fli", system: "moon.fill", tint: .orange,
                          cmd: ["cmd": "power", "action": "sleep"], confirm: "Ta vë PC-në në gjumë?"),
            ControlAction(title: "Rinis", system: "arrow.clockwise", tint: .orange,
                          cmd: ["cmd": "power", "action": "restart"], confirm: "Ta rinis PC-në?"),
            ControlAction(title: "Fik PC-në", system: "power", tint: .red,
                          cmd: ["cmd": "power", "action": "shutdown"], confirm: "Ta fik PC-në tani?"),
        ]
    }

    var body: some View {
        NavigationView {
            ScrollView {
                LazyVGrid(columns: cols, spacing: 14) {
                    ForEach(actions) { a in
                        Button {
                            if a.confirm != nil { pending = a } else { conn.agentCmd(a.cmd) }
                        } label: {
                            VStack(spacing: 8) {
                                Image(systemName: a.system).font(.system(size: 28, weight: .semibold))
                                Text(a.title).font(.subheadline).multilineTextAlignment(.center).lineLimit(2)
                            }
                            .frame(maxWidth: .infinity, minHeight: 96)
                            .padding(.vertical, 12)
                            .background(a.tint.opacity(0.22))
                            .overlay(RoundedRectangle(cornerRadius: 16).stroke(a.tint.opacity(0.55), lineWidth: 1))
                            .foregroundColor(.primary)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                        }
                    }
                }
                .padding()
            }
            .navigationTitle("Kontrolli i PC-së")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Mbyll") { dismiss() } } }
            .disabled(!conn.connected)
            .alert(item: $pending) { a in
                Alert(title: Text(a.confirm ?? ""),
                      primaryButton: .destructive(Text("Po")) { conn.agentCmd(a.cmd) },
                      secondaryButton: .cancel(Text("Jo")))
            }
        }
        .navigationViewStyle(.stack)
    }
}
