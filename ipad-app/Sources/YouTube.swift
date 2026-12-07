import SwiftUI
import UIKit

extension YTEvent: Identifiable {
    var id: String { path + "|" + (link ?? "") }
}

func isVideoPath(_ p: String) -> Bool {
    ["mp4", "mov", "m4v", "mxf", "avi", "mkv", "webm"].contains((p as NSString).pathExtension.lowercased())
}

struct UploadDraft: Identifiable, Equatable {
    let path: String
    let name: String
    var id: String { path }
}

/// "Upload to YouTube?" - title + visibility, then the PC does the upload in Chrome.
struct YouTubeUploadSheet: View {
    @EnvironmentObject var conn: Connection
    let draft: UploadDraft
    let onClose: () -> Void
    @State private var title = ""
    @State private var visibility = "unlisted"

    init(draft: UploadDraft, onClose: @escaping () -> Void) {
        self.draft = draft
        self.onClose = onClose
    }

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("Videoja")) {
                    Label(draft.name, systemImage: "film")
                }
                Section(header: Text("Titulli në YouTube")) {
                    TextField("Titulli", text: $title)
                }
                Section(header: Text("Dukshmëria"),
                        footer: Text("Unlisted = e sheh vetëm kush e ka linkun.")) {
                    Picker("Dukshmëria", selection: $visibility) {
                        Text("Unlisted").tag("unlisted")
                        Text("Private").tag("private")
                        Text("Publike").tag("public")
                    }
                    .pickerStyle(.segmented)
                }
                if !conn.ytLoggedIn {
                    Section(footer: Text("Hapet Chrome në PC: hyr në llogarinë e YouTube-it një herë, pastaj mbylle dritaren.")) {
                        Button { conn.ytLogin() } label: { Label("Lidhu me YouTube (një herë)", systemImage: "person.crop.circle.badge.plus") }
                    }
                }
                Section(footer: Text("Ngarkimi bëhet në PC përmes Chrome-it. Kur mbaron, të pyes kujt t'ia dërgoj linkun në Teams.")) {
                    Button {
                        conn.ytUpload(draft.path, title: title, visibility: visibility)
                        onClose()
                    } label: {
                        Label("Fillo ngarkimin", systemImage: "arrow.up.circle.fill").font(.headline)
                    }
                    .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .navigationTitle("Ngarko në YouTube")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Anulo") { onClose() } } }
        }
        .navigationViewStyle(.stack)
        .preferredColorScheme(.dark)
        .onAppear {
            title = (draft.name as NSString).deletingPathExtension
            visibility = conn.ytVisibility
            conn.ytStatus()
        }
    }
}

/// Small card (bottom-left) while the upload runs.
struct YouTubeProgressCard: View {
    let job: YTEvent

    init(job: YTEvent) { self.job = job }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "play.rectangle.fill").foregroundColor(.red).font(.system(size: 20))
            VStack(alignment: .leading, spacing: 4) {
                Text(label).font(.system(size: 12, weight: .bold))
                Text(((job.batch ?? 1) > 1 ? "\(job.index ?? 1)/\(job.batch ?? 1) · " : "") + (job.title ?? job.name)).font(.system(size: 11)).foregroundColor(Theme.textDim).lineLimit(1)
                RenderBar(percent: job.state == "uploading" ? Double(job.percent ?? 0) : nil, height: 5)
                    .frame(width: 200)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14).fill(Theme.panel))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.stroke))
        .shadow(color: .black.opacity(0.4), radius: 10)
        .foregroundColor(.white)
    }

    private var label: String {
        switch job.state {
        case "preparing": return "YouTube: po përgatitem…"
        case "opening": return "YouTube: po hap Studio-n…"
        default: return "YouTube: po ngarkohet \(job.percent ?? 0)%"
        }
    }
}

/// After the upload: who gets the link in Teams?
struct ShareLinkSheet: View {
    @EnvironmentObject var conn: Connection
    let job: YTEvent
    let onClose: () -> Void
    @State private var selected: Set<String> = []
    @State private var message = ""
    @State private var copied = false

    init(job: YTEvent, onClose: @escaping () -> Void) {
        self.job = job
        self.onClose = onClose
    }

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text(job.state == "done" ? "U ngarkua në YouTube ✓"
                                                       : "Linku është gati – ngarkimi vazhdon në sfond")) {
                    HStack {
                        Text(job.link ?? "").font(.system(size: 14, design: .monospaced)).lineLimit(1)
                        Spacer()
                        Button(copied ? "U kopjua (PC + iPad)" : "Kopjo") {
                            UIPasteboard.general.string = job.link
                            conn.copyToPC(job.link ?? "")      // ready for Ctrl+V on the PC
                            copied = true
                        }
                    }
                }
                Section(header: Text("Mesazhi")) {
                    TextField("Mesazhi", text: $message)
                }
                Section(header: Text("Kujt t'ia dërgoj në Teams?"),
                        footer: Text(conn.contacts.isEmpty ? "Shto kolegët te editori në PC › 👥 Kolegët." :
                                     "Teams hapet në PC dhe mesazhi dërgohet vetë te secili.")) {
                    ForEach(conn.contacts) { c in
                        Button {
                            if selected.contains(c.email) { selected.remove(c.email) } else { selected.insert(c.email) }
                        } label: {
                            HStack(spacing: 12) {
                                ZStack {
                                    Circle().fill(Theme.accent.opacity(0.35))
                                    Text(initials(c.name)).font(.system(size: 13, weight: .bold))
                                }
                                .frame(width: 34, height: 34)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(c.name + ((c.fav ?? false) ? " ⭐" : "")).font(.system(size: 15, weight: .semibold))
                                    Text(c.email).font(.system(size: 11)).foregroundColor(.secondary)
                                }
                                Spacer()
                                Image(systemName: selected.contains(c.email) ? "checkmark.circle.fill" : "circle")
                                    .foregroundColor(selected.contains(c.email) ? Theme.accent : .secondary)
                                    .font(.system(size: 22))
                            }
                            .foregroundColor(.primary)
                        }
                    }
                }
                Section {
                    Button {
                        conn.teamsSend(Array(selected), link: job.link ?? "", title: job.title ?? job.name, message: message)
                        onClose()
                    } label: {
                        Label(selected.isEmpty ? "Zgjidh kolegët" : "Dërgo te \(selected.count) në Teams",
                              systemImage: "paperplane.fill").font(.headline)
                    }
                    .disabled(selected.isEmpty)
                }
            }
            .navigationTitle("Dërgo linkun")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Mbyll") { onClose() } } }
        }
        .navigationViewStyle(.stack)
        .preferredColorScheme(.dark)
        .onAppear {
            conn.ytStatus()
            message = "\(job.title ?? job.name): \(job.link ?? "")"
        }
    }

    private func initials(_ name: String) -> String {
        name.split(separator: " ").prefix(2).compactMap { $0.first }.map(String.init).joined().uppercased()
    }
}
