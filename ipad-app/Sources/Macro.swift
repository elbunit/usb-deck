import SwiftUI

struct MacroMessage: Decodable {
    let state: String          // recording | stopped | saved | error | idle
    let count: Int?
    let steps: [String]?
    let text: String?
}

/// What the macro recorder is doing (shown as a red bar while recording, a sheet after ⏹).
struct MacroState: Equatable {
    var state = "idle"
    var count = 0
    var steps: [String] = []
}

/// Red bar at the top while recording: pulsing dot, number of steps, ⏹ Stop, ✕ Cancel.
struct MacroRecordingBar: View {
    @EnvironmentObject var conn: Connection
    @State private var blink = false

    var body: some View {
        HStack(spacing: 14) {
            Circle()
                .fill(Color.red)
                .frame(width: 14, height: 14)
                .shadow(color: .red, radius: blink ? 10 : 2)
                .opacity(blink ? 1 : 0.45)
            VStack(alignment: .leading, spacing: 1) {
                Text("Duke regjistruar makro")
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                Text("Bëje punën në PC · \(conn.macro.count) hapa")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.white.opacity(0.7))
                    .monospacedDigit()
            }
            Spacer(minLength: 10)
            Button { conn.macroCancel() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .bold))
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(Color.white.opacity(0.12)))
            }
            .buttonStyle(.plain)
            Button { conn.macroStop() } label: {
                Label("Ndalo", systemImage: "stop.fill")
                    .font(.system(size: 15, weight: .bold))
                    .padding(.horizontal, 16).frame(height: 38)
                    .background(Capsule().fill(Color.white))
                    .foregroundColor(.black)
            }
            .buttonStyle(.plain)
        }
        .foregroundColor(.white)
        .padding(.leading, 18).padding(.trailing, 8)
        .frame(width: 480, height: 58)
        .background(Capsule(style: .continuous).fill(Color(red: 0.55, green: 0.05, blue: 0.08)))
        .overlay(Capsule(style: .continuous).strokeBorder(Color.red.opacity(0.7), lineWidth: 1.5))
        .shadow(color: .red.opacity(0.45), radius: 18, y: 4)
        .padding(.top, 70)        // below the top bar
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear {
            withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) { blink = true }
        }
    }
}

/// After ⏹: see the recorded steps, try them, give a name / icon / colour and save as a button.
struct MacroSaveSheet: View {
    @EnvironmentObject var conn: Connection
    @Environment(\.dismiss) private var dismiss
    let profile: Profile
    let page: String      // name of the page on screen (the new button goes there if it has room)

    @State private var name = "Makro"
    @State private var symbol = "record.circle"
    @State private var color = "#E0533D"

    private let symbols = ["record.circle", "wand.and.stars", "bolt.fill", "sparkles", "scissors",
                           "film", "textformat", "paintbrush.fill", "square.stack.3d.up.fill",
                           "arrow.triangle.2.circlepath", "speedometer", "star.fill"]
    private let colors = ["#E0533D", "#D9822B", "#D9A400", "#1FA37A", "#2F6FED", "#7B4FD6", "#C2185B", "#454B57"]

    var body: some View {
        NavigationView {
            Form {
                Section {
                    TextField("Emri i butonit", text: $name)
                        .font(.system(size: 18, weight: .semibold))
                } header: { Text("Emri") }

                Section {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 10) {
                        ForEach(symbols, id: \.self) { s in
                            Button { symbol = s } label: {
                                Image(systemName: s)
                                    .font(.system(size: 20, weight: .semibold))
                                    .frame(width: 46, height: 46)
                                    .background(RoundedRectangle(cornerRadius: 11)
                                        .fill(symbol == s ? Color(hex: color, fallback: .red) : Color.white.opacity(0.08)))
                                    .foregroundColor(.white)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    HStack(spacing: 10) {
                        ForEach(colors, id: \.self) { c in
                            Button { color = c } label: {
                                Circle().fill(Color(hex: c, fallback: .gray))
                                    .frame(width: 32, height: 32)
                                    .overlay(Circle().strokeBorder(Color.white, lineWidth: color == c ? 3 : 0))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                } header: { Text("Ikona dhe ngjyra") }

                Section {
                    if conn.macro.steps.isEmpty {
                        Text("Nuk u regjistrua asnjë hap.").foregroundColor(Theme.textDim)
                    } else {
                        ForEach(Array(conn.macro.steps.enumerated()), id: \.offset) { i, s in
                            HStack(spacing: 10) {
                                Text("\(i + 1)").font(.system(size: 12, weight: .bold)).monospacedDigit()
                                    .foregroundColor(Theme.textDim).frame(width: 24, alignment: .trailing)
                                Text(s).font(.system(size: 14))
                            }
                        }
                    }
                    Button {
                        conn.macroTest()
                    } label: {
                        Label("Provoje në PC", systemImage: "play.circle.fill")
                    }
                    .disabled(conn.macro.steps.isEmpty)
                } header: {
                    Text("Hapat (\(conn.macro.count))")
                } footer: {
                    Text("Shkurtesat dhe teksti punojnë gjithmonë. Klikimet ruhen sipas pozicionit në dritaren e programit – nëse i ndryshon vendin paneleve, regjistroje përsëri. Hapat i ndryshon edhe te editori në PC.")
                }
            }
            .navigationTitle("Ruaje makron")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hidhe", role: .destructive) {
                        conn.macroCancel()
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Ruaj si buton") {
                        conn.macroSave(name: name.trimmingCharacters(in: .whitespaces).isEmpty ? "Makro" : name,
                                       symbol: symbol, color: color, profile: profile, page: page)
                        dismiss()
                    }
                    .disabled(conn.macro.steps.isEmpty)
                    .font(.headline)
                }
            }
        }
        .navigationViewStyle(.stack)
    }
}
