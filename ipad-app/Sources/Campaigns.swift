import SwiftUI
import UIKit

/// "Kampanjat": templates per campaign (intro, outro, lower thirds, end cards...).
/// One tap puts a template into the open project: .aep -> After Effects, .mogrt -> Premiere
/// timeline at the playhead, video / images -> whichever of the two is open.
struct CampaignsView: View {
    @EnvironmentObject var conn: Connection
    @AppStorage("usbdeck.campaign") private var selected = ""
    @AppStorage("usbdeck.campaignTimeline") private var toTimeline = true
    @State private var filter = "all"
    @State private var flashed: String?
    @State private var showNew = false
    @State private var newName = ""

    private let filters: [(String, String)] = [
        ("all", "Të gjitha"), ("ae", "After Effects"), ("mogrt", "MOGRT"), ("premiere", "Premiere"),
        ("video", "Video"), ("image", "Foto"), ("graphic", "Grafika"), ("audio", "Audio"),
    ]

    private var templates: [TemplateItem] {
        guard let t = conn.campaignTemplates, t.campaign == selected else { return [] }
        return filter == "all" ? t.items : t.items.filter { $0.kind == filter }
    }

    var body: some View {
        HStack(spacing: 0) {
            list
                .frame(width: 230)
                .background(Theme.panel.opacity(0.6))
            Divider().background(Theme.stroke)
            detail
        }
        .foregroundColor(.white)
        .onAppear {
            conn.requestCampaigns()
            if !selected.isEmpty { conn.requestTemplates(selected) }
        }
        .onChange(of: conn.campaigns) { list in
            if selected.isEmpty || !list.contains(where: { $0.name == selected }), let first = list.first {
                selected = first.name
                conn.requestTemplates(first.name)
            }
        }
        .sheet(isPresented: $showNew) { newSheet }
    }

    // MARK: campaigns list

    private var list: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Kampanjat").font(.system(size: 20, weight: .bold))
                Spacer()
                Button { newName = ""; showNew = true } label: {
                    Image(systemName: "plus").font(.system(size: 15, weight: .bold))
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(Theme.accent))
                }
            }
            .padding(.bottom, 4)
            ScrollView {
                VStack(spacing: 4) {
                    ForEach(conn.campaigns) { c in
                        Button {
                            selected = c.name
                            filter = "all"
                            conn.requestTemplates(c.name)
                        } label: {
                            HStack {
                                Image(systemName: "megaphone.fill")
                                    .foregroundColor(c.name == selected ? .white : Theme.textDim)
                                Text(c.name).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                                Spacer()
                                Text("\(c.count)").font(.system(size: 12)).foregroundColor(Theme.textDim)
                            }
                            .padding(.horizontal, 10).padding(.vertical, 9)
                            .background(RoundedRectangle(cornerRadius: 10).fill(c.name == selected ? Theme.accent.opacity(0.35) : Color.clear))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            if conn.campaigns.isEmpty {
                Text("Krijo një kampanjë me +, pastaj fut shabllonet në folderin e saj (ose te editori në PC › 📣 Kampanjat).")
                    .font(.system(size: 12)).foregroundColor(Theme.textDim)
            }
        }
        .padding(14)
    }

    // MARK: templates

    private var detail: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Text(selected.isEmpty ? "—" : selected).font(.system(size: 22, weight: .bold)).lineLimit(1)
                Spacer()
                Toggle(isOn: $toTimeline) {
                    Text("Video/foto edhe në timeline").font(.system(size: 13, weight: .semibold))
                }
                .toggleStyle(SwitchToggleStyle(tint: Theme.accent))
                .fixedSize()
                Button { conn.openCampaignFolder(selected) } label: {
                    Image(systemName: "folder").font(.system(size: 18, weight: .semibold))
                }
                Button { conn.requestCampaigns(); if !selected.isEmpty { conn.requestTemplates(selected) } } label: {
                    Image(systemName: "arrow.clockwise").font(.system(size: 18, weight: .semibold))
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(filters, id: \.0) { f in
                        let all = conn.campaignTemplates?.campaign == selected ? (conn.campaignTemplates?.items ?? []) : []
                        let n = f.0 == "all" ? all.count : all.filter { $0.kind == f.0 }.count
                        if f.0 == "all" || n > 0 {
                            Button { filter = f.0 } label: {
                                Text("\(f.1) \(n)")
                                    .font(.system(size: 13, weight: .semibold))
                                    .padding(.horizontal, 12).padding(.vertical, 7)
                                    .background(Capsule().fill(filter == f.0 ? Theme.accent : Theme.raised))
                                    .foregroundColor(.white)
                            }
                        }
                    }
                }
            }
            if templates.isEmpty {
                Spacer()
                VStack(spacing: 10) {
                    Image(systemName: "rectangle.stack.badge.plus").font(.system(size: 44)).foregroundColor(Theme.textDim)
                    Text("Asnjë shabllon këtu").font(.system(size: 18, weight: .bold))
                    Text("Fut intro, outro, lower thirds, end cards (.aep, .mogrt, video, PNG…) në folderin e kampanjës – prek 📁 lart.")
                        .font(.system(size: 12)).foregroundColor(Theme.textDim)
                        .multilineTextAlignment(.center).frame(maxWidth: 520)
                }
                .frame(maxWidth: .infinity)
                Spacer()
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 180), spacing: 12)], spacing: 12) {
                        ForEach(templates) { t in tile(t) }
                    }
                    .padding(.bottom, 8)
                }
                Text("Prek: .aep → After Effects · .mogrt → Premiere te playhead-i · video/foto → programi që është përpara.")
                    .font(.system(size: 11)).foregroundColor(Theme.textDim)
            }
        }
        .padding(16)
    }

    private func tile(_ t: TemplateItem) -> some View {
        Button {
            flashed = t.id
            conn.useTemplate(t.path, campaign: selected, timeline: toTimeline)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { if flashed == t.id { flashed = nil } }
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                ZStack {
                    Rectangle().fill(Color.black.opacity(0.4))
                    if let b64 = t.thumb, let data = Data(base64Encoded: b64), let img = UIImage(data: data) {
                        Image(uiImage: img).resizable().aspectRatio(contentMode: .fit)
                    } else {
                        VStack(spacing: 6) {
                            Image(systemName: symbol(t.kind)).font(.system(size: 30))
                            Text(label(t.kind)).font(.system(size: 11, weight: .heavy))
                        }
                        .foregroundColor(color(t.kind))
                    }
                }
                .frame(height: 104)
                .clipped()
                .overlay(Text(label(t.kind))
                    .font(.system(size: 9, weight: .heavy))
                    .padding(.horizontal, 6).padding(.vertical, 3)
                    .background(Capsule().fill(color(t.kind)))
                    .foregroundColor(.black)
                    .padding(7), alignment: .topLeading)

                VStack(alignment: .leading, spacing: 3) {
                    Text(t.name).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                    Text([t.group, t.size].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.system(size: 10)).foregroundColor(Theme.textDim).lineLimit(1)
                }
                .padding(.horizontal, 10).padding(.vertical, 8)
            }
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.raised))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(flashed == t.id ? Theme.accent : Theme.stroke, lineWidth: flashed == t.id ? 3 : 1))
            .scaleEffect(flashed == t.id ? 0.96 : 1)
            .animation(.easeOut(duration: 0.12), value: flashed)
            .foregroundColor(.white)
        }
        .buttonStyle(.plain)
        .contextMenu {
            if t.kind == "video" || t.kind == "image" || t.kind == "graphic" || t.kind == "audio" {
                Button { conn.useTemplate(t.path, campaign: selected, timeline: true) } label: {
                    Label("Vendose në timeline", systemImage: "rectangle.stack.badge.plus")
                }
                Button { conn.useTemplate(t.path, campaign: selected, timeline: false) } label: {
                    Label("Vetëm importo në projekt", systemImage: "tray.and.arrow.down")
                }
            }
            Button { conn.revealDownload(t.path) } label: { Label("Shfaqe në folder", systemImage: "folder") }
            Button { conn.openDownload(t.path) } label: { Label("Hape në PC", systemImage: "arrow.up.forward.app") }
        }
    }

    private var newSheet: some View {
        NavigationView {
            Form {
                Section(header: Text("Emri i kampanjës")) {
                    TextField("p.sh. Black Friday 2026", text: $newName)
                }
                Section(footer: Text("Krijohet një folder në PC; fut aty shabllonet e kampanjës.")) {
                    Button("Krijo kampanjën") {
                        let n = newName.trimmingCharacters(in: .whitespaces)
                        guard !n.isEmpty else { return }
                        conn.newCampaign(n)
                        selected = n
                        showNew = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { conn.requestTemplates(n) }
                    }
                    .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .navigationTitle("Kampanjë e re")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Anulo") { showNew = false } } }
        }
        .navigationViewStyle(.stack)
        .preferredColorScheme(.dark)
    }

    private func label(_ k: String) -> String {
        ["ae": "AE", "mogrt": "MOGRT", "premiere": "PR", "video": "VIDEO", "image": "FOTO", "audio": "AUDIO"][k] ?? "GRAFIKË"
    }

    private func symbol(_ k: String) -> String {
        switch k {
        case "ae": return "sparkles"
        case "mogrt": return "textformat.alt"
        case "premiere": return "film.stack"
        case "video": return "film"
        case "image": return "photo"
        case "audio": return "waveform"
        default: return "scribble.variable"
        }
    }

    private func color(_ k: String) -> Color {
        switch k {
        case "ae": return Color(red: 0.62, green: 0.5, blue: 1)
        case "mogrt": return Color(red: 1, green: 0.62, blue: 0.3)
        case "premiere": return Color(red: 0.55, green: 0.45, blue: 1)
        case "video": return Color(red: 0.35, green: 0.75, blue: 1)
        case "image": return Color(red: 0.3, green: 0.9, blue: 0.6)
        case "audio": return Color(red: 1, green: 0.85, blue: 0.3)
        default: return Color(red: 1, green: 0.5, blue: 0.6)
        }
    }
}
