import SwiftUI

// MARK: - Model

struct QCCheck: Decodable, Identifiable, Equatable {
    let ok: Bool
    let label: String
    let detail: String
    var id: String { label }
}

struct QCReport: Decodable, Identifiable, Equatable {
    let name: String
    let all_ok: Bool
    let checks: [QCCheck]
    let id = UUID()
    enum CodingKeys: String, CodingKey { case name, all_ok, checks }
}

// MARK: - Sheet

struct QCSheet: View {
    let report: QCReport
    let onClose: () -> Void

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text(report.all_ok
                                     ? "✅ Gati për dorëzim"
                                     : "⚠️ KUJDES — ka çështje shqetësuese, shikoji para dorëzimit")) {
                    ForEach(report.checks) { c in
                        HStack(alignment: .top, spacing: 10) {
                            Circle().fill(c.ok ? Theme.ok : Theme.bad)
                                .frame(width: 10, height: 10).padding(.top, 5)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(c.label).font(.system(size: 14, weight: .semibold))
                                Text(c.detail).font(.system(size: 13)).foregroundColor(Theme.textDim)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
            .navigationTitle(report.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Mbyll") { onClose() } } }
        }
        .navigationViewStyle(.stack)
        .preferredColorScheme(.dark)
    }
}
