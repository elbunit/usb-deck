import SwiftUI
import UIKit

/// "Shkarkimet": the newest files in Downloads (and files sent from the iPad), with thumbnails.
/// Tap one -> it is imported into the open project (After Effects if it's in front, else Premiere).
struct DownloadsView: View {
    @EnvironmentObject var conn: Connection
    @AppStorage("usbdeck.downloadsTimeline") private var toTimeline = false
    @State private var filter = "all"
    @State private var flashed: String?
    @State private var now = Date()
    @State private var ytDraft: UploadDraft?
    private let tick = Timer.publish(every: 30, on: .main, in: .common).autoconnect()

    private let filters: [(String, String, String)] = [
        ("all", "Të gjitha", "square.grid.2x2"), ("image", "Foto", "photo"), ("video", "Video", "film"),
        ("audio", "Audio", "waveform"), ("graphic", "Grafika", "scribble.variable"),
    ]

    private var items: [DownloadItem] {
        filter == "all" ? conn.downloads : conn.downloads.filter { $0.kind == filter }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Shkarkimet").font(.system(size: 22, weight: .bold))
                    Text("Prek një skedar → importohet në projektin e hapur (After Effects ose Premiere).")
                        .font(.system(size: 12)).foregroundColor(Theme.textDim)
                }
                Spacer()
                Toggle(isOn: $toTimeline) {
                    Text("Edhe në timeline").font(.system(size: 13, weight: .semibold))
                }
                .toggleStyle(SwitchToggleStyle(tint: Theme.accent))
                .fixedSize()
                Button { conn.requestDownloads() } label: {
                    Image(systemName: "arrow.clockwise").font(.system(size: 18, weight: .semibold))
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(filters, id: \.0) { f in
                        let count = f.0 == "all" ? conn.downloads.count : conn.downloads.filter { $0.kind == f.0 }.count
                        Button { filter = f.0 } label: {
                            HStack(spacing: 6) {
                                Image(systemName: f.2)
                                Text("\(f.1) \(count)")
                            }
                            .font(.system(size: 13, weight: .semibold))
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(Capsule().fill(filter == f.0 ? Theme.accent : Theme.raised))
                            .foregroundColor(.white)
                        }
                    }
                }
            }

            if items.isEmpty {
                Spacer()
                VStack(spacing: 10) {
                    Image(systemName: "tray").font(.system(size: 44)).foregroundColor(Theme.textDim)
                    Text("Asgjë e re këtu").font(.system(size: 18, weight: .bold))
                    Text("Shfaqen skedarët e 14 ditëve të fundit nga: " +
                         (conn.downloadFolders.isEmpty ? "Downloads" : conn.downloadFolders.joined(separator: " · ")))
                        .font(.system(size: 12)).foregroundColor(Theme.textDim)
                        .multilineTextAlignment(.center).frame(maxWidth: 560)
                }
                .frame(maxWidth: .infinity)
                Spacer()
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 12)], spacing: 12) {
                        ForEach(items) { item in tile(item) }
                    }
                    .padding(.bottom, 8)
                }
            }
        }
        .padding(16)
        .foregroundColor(.white)
        .onAppear { conn.requestDownloads() }
        .sheet(item: $ytDraft) { d in YouTubeUploadSheet(draft: d) { ytDraft = nil }.environmentObject(conn) }
        .onReceive(tick) { now = $0 }
    }

    private func tile(_ item: DownloadItem) -> some View {
        Button {
            flashed = item.id
            conn.importDownload(item.path, timeline: toTimeline)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { if flashed == item.id { flashed = nil } }
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                ZStack {
                    Rectangle().fill(Color.black.opacity(0.35))
                    if let b64 = item.thumb, let data = Data(base64Encoded: b64), let img = UIImage(data: data) {
                        Image(uiImage: img)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                    } else {
                        Image(systemName: symbol(item.kind))
                            .font(.system(size: 34))
                            .foregroundColor(color(item.kind))
                    }
                    if isNew(item) {
                        Text("E RE")
                            .font(.system(size: 10, weight: .heavy))
                            .padding(.horizontal, 7).padding(.vertical, 3)
                            .background(Capsule().fill(Theme.ok))
                            .foregroundColor(.black)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                            .padding(8)
                    }
                }
                .frame(height: 108)
                .clipped()

                VStack(alignment: .leading, spacing: 3) {
                    Text(item.name)
                        .font(.system(size: 12, weight: .semibold))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    HStack(spacing: 6) {
                        Image(systemName: symbol(item.kind)).foregroundColor(color(item.kind))
                        Text(ago(item.time))
                        Spacer(minLength: 0)
                        Text(item.size)
                    }
                    .font(.system(size: 10))
                    .foregroundColor(Theme.textDim)
                }
                .padding(.horizontal, 10).padding(.vertical, 8)
            }
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.raised))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(flashed == item.id ? Theme.accent : Theme.stroke, lineWidth: flashed == item.id ? 3 : 1))
            .scaleEffect(flashed == item.id ? 0.96 : 1)
            .animation(.easeOut(duration: 0.12), value: flashed)
            .foregroundColor(.white)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button { conn.importDownload(item.path, timeline: true) } label: {
                Label("Importo dhe vendose në timeline", systemImage: "rectangle.stack.badge.plus")
            }
            Button { conn.importDownload(item.path, timeline: false) } label: {
                Label("Vetëm importo në projekt", systemImage: "tray.and.arrow.down")
            }
            if item.kind == "video" {
                Button { ytDraft = UploadDraft(path: item.path, name: item.name) } label: {
                    Label("Ngarko në YouTube", systemImage: "play.rectangle.fill")
                }
            }
            Button { conn.revealDownload(item.path) } label: { Label("Shfaqe në folder", systemImage: "folder") }
            Button { conn.openDownload(item.path) } label: { Label("Hape në PC", systemImage: "arrow.up.forward.app") }
        }
    }

    private func isNew(_ item: DownloadItem) -> Bool { now.timeIntervalSince1970 - item.time < 15 * 60 }

    private func ago(_ t: Double) -> String {
        let s = max(0, Int(now.timeIntervalSince1970 - t))
        if s < 60 { return "tani" }
        if s < 3600 { return "para \(s / 60) min" }
        if s < 86400 { return "para \(s / 3600) orë" }
        return "para \(s / 86400) ditë"
    }

    private func symbol(_ kind: String) -> String {
        switch kind {
        case "image": return "photo"
        case "video": return "film"
        case "audio": return "waveform"
        default: return "doc.richtext"
        }
    }

    private func color(_ kind: String) -> Color {
        switch kind {
        case "image": return Color(red: 0.35, green: 0.75, blue: 1)
        case "video": return Color(red: 0.7, green: 0.5, blue: 1)
        case "audio": return Color(red: 0.3, green: 0.9, blue: 0.6)
        default: return Color(red: 1, green: 0.7, blue: 0.3)
        }
    }
}
