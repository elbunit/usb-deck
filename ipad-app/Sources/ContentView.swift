import SwiftUI
import UIKit

enum Tool: String, CaseIterable {
    case premiere, products, campaigns, downloads, scopes, mixer, music, screen, ai, beats, transfer, revisions, brands, projects, expressions, time, docs

    var title: String {
        switch self {
        case .premiere: return "Premiere"
        case .downloads: return "Shkarkimet"
        case .campaigns: return "Kampanjat"
        case .products: return "Produktet"
        case .scopes: return "Scopes"
        case .mixer: return "Mikseri"
        case .music: return "Muzika"
        case .ai: return "Asistenti AI"
        case .beats: return "Ritmi"
        case .screen: return "Monitori"
        case .transfer: return "Dërgo te PC"
        case .revisions: return "Korrigjime"
        case .brands: return "Brendet"
        case .projects: return "Projektet"
        case .expressions: return "Expressions"
        case .time: return "Koha"
        case .docs: return "Dokumente"
        }
    }

    var symbol: String {
        switch self {
        case .premiere: return "film.stack"
        case .downloads: return "arrow.down.circle.fill"
        case .campaigns: return "megaphone.fill"
        case .products: return "shippingbox.fill"
        case .scopes: return "waveform.path.ecg.rectangle"
        case .mixer: return "slider.vertical.3"
        case .music: return "music.note"
        case .ai: return "brain.head.profile"
        case .beats: return "metronome"
        case .screen: return "display"
        case .transfer: return "square.and.arrow.up.on.square"
        case .revisions: return "checklist"
        case .brands: return "paintpalette.fill"
        case .projects: return "folder.fill"
        case .expressions: return "curlybraces"
        case .time: return "timer"
        case .docs: return "doc.richtext"
        }
    }
}

struct ContentView: View {
    @EnvironmentObject var conn: Connection
    @State private var wtFile: SendFile?          // a render to send with WeTransfer (choose recipients)
    @State private var stationFile: SendFile?     // a render to send from the one-tap station pad
    @EnvironmentObject var pp: PremiereModel
    @State private var pageByProfile: [String: Int] = [:]
    @State private var showPanel = true
    @State private var panelTab = 0           // 0 = Jog, 1 = Ease
    @State private var jogModeByProfile: [String: String] = [:]
    @AppStorage("jogBig") private var jogBig = false
    @AppStorage("jogClickSound") private var jogSound = true
    @State private var dimmed = false
    @State private var savedBrightness: CGFloat = 0.8
    @State private var resting = false
    @State private var lampOn = false               // the "render lamp" (whole screen fills with colour)
    @AppStorage("usbdeck.renderLamp.auto") private var lampAuto = true
    @State private var ytDraft: UploadDraft?
    @State private var shareJob: YTEvent?
    @State private var sharedLink: String?
    @State private var lastTouch = Date()
    @AppStorage("usbdeck.restMinutes") private var restMinutes = 5
    private let restTimer = Timer.publish(every: 15, on: .main, in: .common).autoconnect()
    @State private var tool: Tool?
    @State private var screenFull = false
    @State private var showAppearance = false
    @State private var showSearch = false
    @State private var homeSheet: HomeSheet?
    @State private var showLibrary = false
    @State private var showGuide = false
    @State private var focus = false
    @State private var sidebarOpen = false
    @State private var showBoot = false
    @State private var bootToken = 0
    @AppStorage(Appearance.slimKey) private var slimSidebar = true
    @AppStorage(Appearance.bootKey) private var bootAnim = true
    @AppStorage(Appearance.themeKey) private var themeRaw = DeckTheme.studio.rawValue
    @AppStorage(Appearance.brandKey) private var brandHex = "#E8336D"
    @AppStorage(Appearance.stripKey) private var showStrip = true

    var body: some View {
        ZStack(alignment: .bottom) {
            AmbientBackground(profileColor: Color(hex: conn.activeProfile?.color, fallback: Theme.accent))
                .onReceive(restTimer) { _ in
                    guard restMinutes > 0, !resting, !lampOn, conn.renderDone == nil, !screenFull else { return }
                    if Date().timeIntervalSince(lastTouch) > Double(restMinutes) * 60 {
                        // rendering? the iPad becomes the render lamp instead of the clock
                        if lampAuto && !conn.renders.isEmpty {
                            withAnimation(.easeIn(duration: 0.8)) { lampOn = true }
                        } else {
                            withAnimation(.easeIn(duration: 0.6)) { resting = true }
                        }
                    }
                }
                .onChange(of: conn.connected) { on in
                    if on { runBoot() }
                }
                .onChange(of: conn.renderDone?.id) { _ in
                    if conn.renderDone != nil { resting = false; lastTouch = Date() }
                }
                .onChange(of: conn.renders.count) { n in
                    // the clock screen is on and a render starts: switch to the lamp
                    if n > 0 && resting && lampAuto {
                        resting = false
                        withAnimation(.easeIn(duration: 0.8)) { lampOn = true }
                    }
                }
                .onChange(of: conn.ytJob) { job in
                    // the link comes as soon as the upload starts: offer Teams right away
                    // (once per video; "done" only opens it if the link came late)
                    guard let job = job, (job.batch ?? 1) <= 1, job.state == "link" || job.state == "done",
                          let link = job.link, !link.isEmpty, sharedLink != link else { return }
                    sharedLink = link
                    resting = false
                    shareJob = job
                }
                .sheet(item: $ytDraft) { d in
                    YouTubeUploadSheet(draft: d) { ytDraft = nil }.environmentObject(conn)
                }

            if conn.config == nil {
                WaitingView(connected: conn.connected)
            } else if let profile = conn.activeProfile, focus {
                FocusDeck(profile: profile) {
                    withAnimation(.spring(response: 0.5, dampingFraction: 0.85)) { focus = false }
                }
                .transition(.opacity.combined(with: .scale(scale: 1.04)))
            } else if let profile = conn.activeProfile {
                VStack(spacing: 0) {
                    // programs always visible at the top, search, render, clock
                    if !screenFull {
                        TopBar(tool: $tool, showPanel: $showPanel, dimmed: dimmed, toggleDim: toggleDim)
                    }
                    HStack(spacing: 0) {
                        Group {
                            switch tool {
                            case .premiere: PremiereView()
                            case .downloads: DownloadsView()
                            case .campaigns: CampaignsView()
                            case .products: ProductsView()
                            case .scopes: ScopesView()
                            case .mixer: MixerView()
                            case .music: MusicView()
                            case .ai: AssistantView()
                            case .beats: BeatsView()
                            case .screen: ScreenView(fullscreen: $screenFull)
                            case .transfer: TransferView()
                            case .revisions: RevisionsView()
                            case .brands: BrandsView()
                            case .projects: ProjectsView()
                            case .expressions: ExpressionsView()
                            case .time: TimeView()
                            case .docs: DocsView()
                            case nil: mainArea(profile)
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .clipped()

                        // right: the wheel + quick actions for this program
                        if tool == nil && showPanel && !screenFull {
                            ScrollView(showsIndicators: false) {
                                VStack(spacing: 12) {
                                    if hasPanel(profile) {
                                        sidePanel(profile)
                                            .background(RoundedRectangle(cornerRadius: 18).fill(Theme.panel))
                                            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Theme.stroke))
                                    }
                                    QuickActionsCard()
                                }
                                .padding(.vertical, 12)
                            }
                            .frame(width: 340)
                            .padding(.trailing, 12)
                            .transition(.move(edge: .trailing).combined(with: .opacity))
                        }
                    }
                    // dock: the tools you use most + "Të gjitha"
                    if !screenFull {
                        DockBar(tool: $tool, badge: { dockBadge($0) })
                    }
                }
                .animation(.easeInOut(duration: 0.2), value: showPanel)
                .onChange(of: tool) { t in
                    if t != .screen { screenFull = false }
                    if let t = t { ToolPrefs.shared.record(t) }
                }
            }

            // "Dynamic Island": messages from the PC grow out of a black capsule at the top
            if conn.macro.state == "recording" {
                MacroRecordingBar()
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .zIndex(9)
            } else {
                IslandView().zIndex(8)
            }

            // banners on top of everything (except the full-screen render screens)
            VStack(spacing: 0) {
                RenderProgressStrip(jobs: Array(conn.renders.values))
                ExpiryBanner()
                Spacer(minLength: 0)
            }
            .ignoresSafeArea(edges: .top)

            // YouTube upload running: small card bottom-left
            if let job = conn.ytJob, ["preparing", "opening", "uploading", "link"].contains(job.state) {
                YouTubeProgressCard(job: job)
                    .padding(.leading, 20).padding(.bottom, 120)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                    .allowsHitTesting(false)
                    .zIndex(7)
            }
            Group {
                Color.clear.frame(width: 0, height: 0)
                    .sheet(item: $shareJob) { job in
                        ShareLinkSheet(job: job) { shareJob = nil }.environmentObject(conn)
                    }
                Color.clear.frame(width: 0, height: 0)
                    .sheet(item: $conn.ytLinks) { batch in
                        ShareLinksSheet(batch: batch) { conn.ytLinks = nil }.environmentObject(conn)
                    }
                Color.clear.frame(width: 0, height: 0)
                    .sheet(item: $wtFile) { f in
                        ExplorerSendSheet(preset: f).environmentObject(conn)
                    }
                    .sheet(item: $stationFile) { f in
                        StationPad(file: f).environmentObject(conn)
                    }
                Color.clear.frame(width: 0, height: 0)
                    .sheet(isPresented: Binding(get: { conn.pngStatus?.ready ?? false },
                                                set: { if !$0 { conn.pngStatus = nil } })) {
                        if let st = conn.pngStatus { PngDeliverSheet(status: st) { conn.pngStatus = nil }.environmentObject(conn) }
                    }
                    .sheet(item: $conn.qcResult) { report in
                        QCSheet(report: report) { conn.qcResult = nil }
                    }
            }

            // WeTransfer / saved project running: small cards bottom-left (above the YouTube one)
            VStack(alignment: .leading, spacing: 10) {
                if let pg = conn.pngStatus, pg.state != nil, pg.state != "ready" {
                    PngCard(status: pg)
                }
                if let pj = conn.pjob, pj.state != nil {
                    PJobCard(status: pj)
                }
                if let wt = conn.wtStatus {
                    WeTransferCard(status: wt) { conn.wtStatus = nil }
                }
            }
            .padding(.leading, 20).padding(.bottom, 200)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            .zIndex(7)

            if showBoot {
                BootOverlay()
                    .transition(.opacity)
                    .zIndex(11)
            }

            Group {
                if lampOn {
                    RenderLamp(onClose: {
                        withAnimation(.easeOut(duration: 0.3)) { lampOn = false }
                        lastTouch = Date()
                    })
                    .transition(.opacity)
                    .zIndex(12)
                }

                if resting {
                    ScreenSaver(onWake: { fromSleep in
                        withAnimation(.easeOut(duration: 0.25)) { resting = false }
                        lastTouch = Date()
                        if fromSleep { runBoot() } else { bootToken += 1 }   // buttons come back in a wave
                    })
                    .transition(.opacity)
                    .zIndex(9)
                }
            }

            if let done = conn.renderDone, done.state == "failed" {
                RenderFailedOverlay(event: done,
                                    onReveal: {
                                        if !done.path.isEmpty { conn.reveal(done.path) }
                                        withAnimation { conn.renderDone = nil }
                                    },
                                    onClose: { withAnimation { conn.renderDone = nil } })
                    .transition(.opacity)
                    .zIndex(10)
            } else if let done = conn.renderDone {
                RenderDoneOverlay(event: done,
                                  onReveal: {
                                      conn.reveal(done.path)
                                      withAnimation { conn.renderDone = nil; conn.renderQC = nil }
                                  },
                                  onClose: { withAnimation { conn.renderDone = nil; conn.renderQC = nil } },
                                  onYouTube: youTubeAction(for: done),
                                  onWeTransfer: weTransferAction(for: done),
                                  qc: conn.renderQC,
                                  onShowQC: { if let q = conn.renderQC { conn.qcResult = q } })
                    .transition(.opacity)
                    .zIndex(10)
            }

            if conn.pcLocked {
                PCLockedOverlay().zIndex(50)
            }
        }
        // a new theme rebuilds the screen so every colour follows it
        .id(themeRaw + brandHex)
        // any touch anywhere resets the rest-screen timer (watched at window level, never steals touches)
        .onAppear { TouchWatcher.install { lastTouch = Date() } }
        .sheet(isPresented: $showAppearance) {
            AppearanceSheet().environmentObject(conn)
        }
        .background(Color.clear.sheet(isPresented: $showSearch) { SearchSheet().environmentObject(conn) })
        .background(Color.clear.sheet(item: $homeSheet) { which in
            switch which {
            case .programs:
                PanelSheet(title: "Programet") { done in LauncherView(onDone: done) }
                    .environmentObject(conn)
                    .onAppear { conn.requestLaunchers() }
            case .folders:
                PanelSheet(title: "Folders") { done in FoldersPanel(onDone: done) }
                    .environmentObject(conn)
                    .onAppear { conn.requestPaths() }
            case .web:
                SitesSheet().environmentObject(conn)
            case .versions:
                VersionsSheet().environmentObject(conn)
            case .cuts:
                CutsSheet().environmentObject(conn).environmentObject(pp)
            case .explorer:
                ExplorerSendSheet().environmentObject(conn)
            case .savedProjects:
                ProjectsSheet().environmentObject(conn)
            case .png:
                PngSheet().environmentObject(conn)
            }
        })
        .background(Color.clear.fullScreenCover(isPresented: $showLibrary) { LibraryView().environmentObject(conn) })
        .onDeckNav(.programs) { homeSheet = .programs }
        .onDeckNav(.folders) { homeSheet = .folders }
        .onDeckNav(.web) { homeSheet = .web }
        .onDeckNav(.versions) { homeSheet = .versions }
        .onDeckNav(.cuts) { homeSheet = .cuts }
        .onDeckNav(.explorer) { homeSheet = .explorer }
        .onDeckNav(.savedProjects) { homeSheet = .savedProjects }
        .onDeckNav(.png) { homeSheet = .png }
        .onDeckNav(.lamp) { withAnimation(.easeIn(duration: 0.5)) { lampOn = true } }
        .onDeckNav(.library) { showLibrary = true }
        .background(Color.clear.sheet(isPresented: $showGuide) { GuideSheet() })
        // "open X" from the search, the guide, ...
        .onDeckNav(.search) { showSearch = true }
        .onDeckNav(.guide) { showGuide = true }
        .onDeckNav(.appearance) { showAppearance = true }
        .onDeckNav(.focus) { withAnimation(.spring(response: 0.5, dampingFraction: 0.85)) { focus = true } }
        .onDeckNav(.jog) { tool = nil; showPanel = true }
        .onReceive(NotificationCenter.default.publisher(for: DeckNav.toolName)) { n in
            if let raw = n.object as? String, let t = Tool(rawValue: raw) {
                focus = false
                tool = t
            }
        }
        .sheet(isPresented: Binding(get: { conn.macro.state == "stopped" },
                                    set: { if !$0 && conn.macro.state == "stopped" { conn.macroCancel() } })) {
            if let profile = conn.activeProfile {
                let pi = pageByProfile[profile.id] ?? 0
                MacroSaveSheet(profile: profile,
                               page: pi < profile.pages.count ? profile.pages[pi].name : "")
                    .environmentObject(conn)
            }
        }
    }

    private func dockBadge(_ t: Tool) -> Color? {
        switch t {
        case .mixer: return conn.mixer?.mic?.muted == true ? Theme.bad : nil
        case .time: return conn.timeSummary?.current != nil ? Theme.bad : nil
        default: return nil
        }
    }

    /// Light runs up the cable, the logo lights up, then the buttons arrive in a wave.
    private func runBoot() {
        guard bootAnim, !showBoot else { bootToken += 1; return }
        withAnimation(.easeOut(duration: 0.2)) { showBoot = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            bootToken += 1
            withAnimation(.easeOut(duration: 0.45)) { showBoot = false }
        }
    }

    /// "Upload to YouTube" button on the render screen - only for video files.
    /// "Dorëzo": the file has a rule → send it right away; otherwise choose the recipients.
    private func weTransferAction(for done: RenderEvent) -> (() -> Void)? {
        guard !done.path.isEmpty else { return nil }
        return {
            // open the one-tap station pad (its first button is "by rules", then each station)
            stationFile = SendFile(path: done.path, name: done.name)
            if conn.wtInfo == nil { conn.wtInfoRequest() }
            withAnimation { conn.renderDone = nil }
        }
    }

    private func youTubeAction(for done: RenderEvent) -> (() -> Void)? {
        guard isVideoPath(done.path) else { return nil }
        return {
            ytDraft = UploadDraft(path: done.path, name: done.name)
            withAnimation { conn.renderDone = nil }
        }
    }

    // MARK: Main grid

    private func mainArea(_ profile: Profile) -> some View {
        let pages = profile.pages
        let current = min(pageByProfile[profile.id] ?? 0, max(pages.count - 1, 0))
        let grid = profile.grid ?? conn.config?.grid ?? GridSize(rows: 4, cols: 5)

        return VStack(spacing: 10) {
            HStack(spacing: 8) {
                if pages.count > 1 {
                    ForEach(Array(pages.enumerated()), id: \.offset) { index, page in
                        Button {
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                                pageByProfile[profile.id] = index
                            }
                        } label: {
                            Text(page.name)
                                .font(.system(size: 14, weight: .bold, design: .rounded))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(Capsule().fill(index == current ? Color(hex: profile.color, fallback: Theme.accent) : Theme.raised))
                                .foregroundColor(.white)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .frame(minHeight: 30)

            if pages.isEmpty {
                Spacer()
                Text("Ky profil nuk ka butona. Shtoji nga editori në PC.")
                    .foregroundColor(Theme.textDim)
                Spacer()
            } else {
                // switching program: the whole grid turns over like a card (3D)
                ZStack {
                    ZStack {
                        ButtonGrid(page: pages[current], grid: grid,
                                   fallback: Color(hex: profile.color, fallback: Theme.defaultButton)) { button, down in
                            conn.buttonEvent(button, profile: profile, down: down)
                        }
                        .id("\(profile.id)-\(current)-\(bootToken)")
                        .transition(.asymmetric(insertion: .opacity.combined(with: .scale(scale: 0.96)),
                                                removal: .opacity.combined(with: .scale(scale: 1.03))))
                    }
                    .id(profile.id)
                    .transition(.asymmetric(
                        insertion: .modifier(active: FlipEffect(angle: -90, fade: 0), identity: FlipEffect(angle: 0, fade: 1)),
                        removal: .modifier(active: FlipEffect(angle: 90, fade: 0), identity: FlipEffect(angle: 0, fade: 1))))
                }
                .animation(.spring(response: 0.6, dampingFraction: 0.82), value: profile.id)
                .padding(.horizontal, 12)
                .padding(.bottom, 12)
                .gesture(
                    DragGesture(minimumDistance: 60)
                        .onEnded { value in
                            guard abs(value.translation.width) > abs(value.translation.height) * 2 else { return }
                            let next = value.translation.width < 0 ? current + 1 : current - 1
                            if next >= 0 && next < pages.count {
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                                    pageByProfile[profile.id] = next
                                }
                            }
                        }
                )
            }
        }
    }

    // MARK: Side panel (jog / ease)

    private func hasPanel(_ profile: Profile) -> Bool {
        profile.jog != nil || profile.ease == true
    }

    private func sidePanel(_ profile: Profile) -> some View {
        let showJog = profile.jog != nil
        let showEase = profile.ease == true
        let tab = (showJog && showEase) ? panelTab : (showJog ? 0 : 1)

        return VStack(spacing: 14) {
            if showJog && showEase {
                Picker("", selection: $panelTab) {
                    Text("Jog").tag(0)
                    Text("Easing").tag(1)
                }
                .pickerStyle(.segmented)
            }
            if tab == 0, let jog = profile.jog {
                jogPanel(profile, jog)
            } else {
                EaseEditorView(enabled: conn.connected) { curve in
                    conn.applyEase(curve)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(16)
    }

    private func jogPanel(_ profile: Profile, _ jog: JogInfo) -> some View {
        let mode = jogModeByProfile[profile.id] ?? jog.modes.first?.id ?? "frame"
        let current = jog.modes.first { $0.id == mode }
        let canBig = current?.big == true
        let big = canBig && jogBig
        return VStack(spacing: 14) {
            if jog.modes.count > 1 {
                // Chips that wrap: After Effects has many modes (frame, scale, rotation, opacity...).
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 6)], spacing: 6) {
                    ForEach(jog.modes) { m in
                        Button {
                            jogModeByProfile[profile.id] = m.id
                            JogFeedback.shared.prepare()
                        } label: {
                            Text(m.label)
                                .font(.system(size: 13, weight: .semibold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                                .frame(maxWidth: .infinity)
                                .frame(height: 32)
                                .background(RoundedRectangle(cornerRadius: 9)
                                    .fill(m.id == mode ? Theme.accent : Theme.raised))
                                .foregroundColor(.white)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            JogWheelView(label: (current?.label ?? "") + (big ? " ×10" : "")) { steps in
                conn.jog(profile: profile, mode: mode, steps: steps, big: big)
            }
            .aspectRatio(1, contentMode: .fit)

            HStack(spacing: 10) {
                if canBig {
                    Button { jogBig.toggle() } label: {
                        Label(jogBig ? "Hap ×10" : "Hap ×1", systemImage: jogBig ? "hare.fill" : "tortoise.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .frame(height: 40)
                            .background(RoundedRectangle(cornerRadius: 10).fill(jogBig ? Theme.accent : Theme.raised))
                            .foregroundColor(.white)
                    }
                    .buttonStyle(.plain)
                }
                Button { jogSound.toggle() } label: {
                    Image(systemName: jogSound ? "speaker.wave.2.fill" : "speaker.slash.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .frame(width: 52, height: 40)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Theme.raised))
                        .foregroundColor(jogSound ? .white : .white.opacity(0.4))
                }
                .buttonStyle(.plain)
            }

            if !jog.transport.isEmpty {
                HStack(spacing: 10) {
                    ForEach(jog.transport, id: \.self) { name in
                        Button {
                            conn.transport(profile: profile, name: name)
                        } label: {
                            Image(systemName: transportSymbol(name))
                                .font(.system(size: 22, weight: .bold))
                                .frame(maxWidth: .infinity)
                                .frame(height: 56)
                                .background(RoundedRectangle(cornerRadius: 12).fill(Theme.raised))
                                .foregroundColor(.white)
                        }
                    }
                }
            }
        }
    }

    private func transportSymbol(_ name: String) -> String {
        switch name {
        case "reverse": return "backward.fill"
        case "stop": return "stop.fill"
        case "forward": return "forward.fill"
        case "play": return "playpause.fill"
        default: return "circle"
        }
    }

    private func toggleDim() {
        if dimmed {
            UIScreen.main.brightness = savedBrightness
        } else {
            savedBrightness = UIScreen.main.brightness
            UIScreen.main.brightness = 0.12
        }
        dimmed.toggle()
    }
}

// MARK: - Grid

private struct ButtonGrid: View {
    @EnvironmentObject var conn: Connection
    let page: Page
    let grid: GridSize
    let fallback: Color
    let onEvent: (DeckButton, Bool) -> Void

    @State private var ripples: [Ripple] = []
    @AppStorage(Appearance.rippleKey) private var rippleOn = true

    private struct Ripple: Identifiable {
        let id = UUID()
        let center: CGPoint
        let size: CGFloat
        let color: Color
    }

    /// One visible pad: its first slot, the button and how many cells it covers.
    private struct Cell: Identifiable {
        let index: Int
        let row: Int
        let col: Int
        let w: Int
        let h: Int
        let button: DeckButton?
        var id: Int { index }
    }

    /// Big buttons (2×1, 1×2, 2×2) take the slots next to them; those slots are skipped.
    private func layout(rows: Int, cols: Int) -> [Cell] {
        var covered = Set<Int>()
        var cells: [Cell] = []
        for index in 0..<(rows * cols) {
            if covered.contains(index) { continue }
            let r = index / cols, c = index % cols
            let button: DeckButton? = index < page.buttons.count ? page.buttons[index] : nil
            let w = button == nil ? 1 : max(1, min(button?.w ?? 1, cols - c))
            let h = button == nil ? 1 : max(1, min(button?.h ?? 1, rows - r))
            if w > 1 || h > 1 {
                for dr in 0..<h {
                    for dc in 0..<w where !(dr == 0 && dc == 0) {
                        covered.insert((r + dr) * cols + c + dc)
                    }
                }
            }
            cells.append(Cell(index: index, row: r, col: c, w: w, h: h, button: button))
        }
        return cells
    }

    private func addRipple(center: CGPoint, size: CGFloat, color: Color) {
        let r = Ripple(center: center, size: size, color: color)
        ripples.append(r)
        if ripples.count > 6 { ripples.removeFirst(ripples.count - 6) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { ripples.removeAll { $0.id == r.id } }
    }

    var body: some View {
        GeometryReader { geo in
            let rows = max(grid.rows, 1)
            let cols = max(grid.cols, 1)
            let spacing: CGFloat = 10
            let cellW = (geo.size.width - spacing * CGFloat(cols - 1)) / CGFloat(cols)
            let fullH = (geo.size.height - spacing * CGFloat(rows - 1)) / CGFloat(rows)
            let cellH = min(fullH, cellW * 1.45)   // fill the height, but never absurdly tall
            let totalH = cellH * CGFloat(rows) + spacing * CGFloat(rows - 1)
            ZStack(alignment: .topLeading) {
                ForEach(layout(rows: rows, cols: cols)) { cell in
                    let button = cell.button
                    let cw = cellW * CGFloat(cell.w) + spacing * CGFloat(cell.w - 1)
                    let ch = cellH * CGFloat(cell.h) + spacing * CGFloat(cell.h - 1)
                    let ox = CGFloat(cell.col) * (cellW + spacing)
                    let oy = CGFloat(cell.row) * (cellH + spacing)
                    DeckButtonView(button: button, fallbackColor: fallback,
                                   ack: button.flatMap { conn.acks[$0.id] },
                                   onDown: {
                                       if let b = button {
                                           if rippleOn {
                                               addRipple(center: CGPoint(x: ox + cw / 2, y: oy + ch / 2),
                                                         size: max(cw, ch) * 3.2,
                                                         color: Color(hex: b.color, fallback: fallback))
                                           }
                                           onEvent(b, true)
                                       }
                                   },
                                   onUp: { if let b = button { onEvent(b, false) } })
                        .frame(width: max(cellW * CGFloat(cell.w) + spacing * CGFloat(cell.w - 1), 10),
                               height: max(cellH * CGFloat(cell.h) + spacing * CGFloat(cell.h - 1), 10))
                        .modifier(WaveIn(index: cell.index))
                        .offset(x: ox, y: oy)
                }
            }
            .frame(width: geo.size.width, height: totalH, alignment: .topLeading)
            // light waves from pressed buttons, over the neighbours
            .overlay(
                ZStack {
                    ForEach(ripples) { r in
                        RippleRing(color: r.color, size: r.size).position(r.center)
                    }
                }
                .allowsHitTesting(false)
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

// MARK: - Sidebar

private struct Sidebar: View {
    @EnvironmentObject var conn: Connection
    @EnvironmentObject var transfers: TransferManager
    @EnvironmentObject var docs: DocStore
    let profile: Profile
    @Binding var showPanel: Bool
    @Binding var tool: Tool?
    let dimmed: Bool
    let toggleDim: () -> Void
    let openAppearance: () -> Void
    var compact = false
    var onToggle: (() -> Void)? = nil
    @State private var expandedGroup: ToolGroup?

    var body: some View {
        if compact {
            rail
        } else {
            full
        }
    }

    /// Thin icon rail (72 pt): more room for the buttons. Tap the logo to open the full sidebar.
    private var rail: some View {
        VStack(spacing: 10) {
            Button { onToggle?() } label: {
                ZStack(alignment: .bottomTrailing) {
                    Image(systemName: "square.grid.3x3.fill")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundColor(Theme.accent)
                        .frame(width: 48, height: 44)
                    Circle().fill(conn.connected ? Theme.ok : Theme.bad)
                        .frame(width: 10, height: 10)
                        .overlay(Circle().strokeBorder(Color.black, lineWidth: 2))
                }
            }
            .buttonStyle(.plain)
            .padding(.top, 14)

            if !conn.renders.isEmpty {
                Image(systemName: "film")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(Theme.accent)
                    .frame(width: 48, height: 26)
                    .background(Capsule().fill(Theme.accent.opacity(0.18)))
            }

            ScrollView(showsIndicators: false) {
                RailGroups(tool: $tool, expanded: $expandedGroup, openFull: { onToggle?() })
            }

            VStack(spacing: 8) {
                SidebarIconButton(symbol: showPanel ? "sidebar.right" : "sidebar.squares.right", active: showPanel) {
                    showPanel.toggle()
                }
                SidebarIconButton(symbol: dimmed ? "sun.max.fill" : "moon.fill", active: dimmed, action: toggleDim)
                SidebarIconButton(symbol: "paintbrush.fill", active: false, action: openAppearance)
                SidebarIconButton(symbol: "lightbulb.fill", active: false) { DeckNav.guide.post() }
            }
            .padding(.bottom, 14)
        }
        .padding(.horizontal, 12)
        .foregroundColor(.white)
    }

    private var full: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "square.grid.3x3.fill")
                    .foregroundColor(Theme.accent)
                Text("USB Deck")
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                Spacer(minLength: 0)
                if let onToggle = onToggle {
                    Button(action: onToggle) {
                        Image(systemName: "chevron.left.2")
                            .font(.system(size: 13, weight: .bold))
                            .frame(width: 30, height: 30)
                            .background(Circle().fill(Theme.raised))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.top, 16)

            StatusPill(connected: conn.connected)

            if let app = conn.activeAppName, !app.isEmpty {
                Text(app)
                    .font(.system(size: 12))
                    .foregroundColor(Theme.textDim)
                    .lineLimit(1)
            }

            if !conn.renders.isEmpty {
                RenderingBadge(jobs: conn.renders.values.sorted { $0.name < $1.name })
            }

            ScrollView(showsIndicators: false) {
                SidebarGroups(tool: $tool, expanded: $expandedGroup, badge: { badge(for: $0) })
            }

            HStack(spacing: 8) {
                SidebarIconButton(symbol: showPanel ? "sidebar.right" : "sidebar.squares.right", active: showPanel) {
                    showPanel.toggle()
                }
                SidebarIconButton(symbol: dimmed ? "sun.max.fill" : "moon.fill", active: dimmed, action: toggleDim)
                SidebarIconButton(symbol: "paintbrush.fill", active: false, action: openAppearance)
                SidebarIconButton(symbol: "lightbulb.fill", active: false) { DeckNav.guide.post() }
            }
            .padding(.bottom, 16)
        }
        .padding(.horizontal, 12)
        .foregroundColor(.white)
    }
}

extension Sidebar {
    fileprivate func badge(for t: Tool) -> Color? {
        switch t {
        case .mixer: return conn.mixer?.mic?.muted == true ? Theme.bad : nil
        case .transfer: return transfers.items.contains(where: { $0.state == .sending || $0.state == .queued }) ? Theme.accent : nil
        case .docs: return docs.incoming.isEmpty ? nil : Theme.accent
        case .time: return conn.timeSummary?.current != nil ? Theme.bad : nil
        default: return nil
        }
    }

    fileprivate func toolTile(_ t: Tool, badge: Color?) -> some View {
        Button {
            tool = (tool == t) ? nil : t
        } label: {
            VStack(spacing: 3) {
                Image(systemName: Symbols.valid(t.symbol) ?? "square.grid.2x2")
                    .font(.system(size: 14, weight: .semibold))
                Text(t.title)
                    .font(.system(size: 9, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .background(RoundedRectangle(cornerRadius: 9).fill(tool == t ? Theme.accent.opacity(0.9) : Theme.raised))
            .overlay(Circle().fill(badge ?? Color.clear).frame(width: 8, height: 8).padding(5), alignment: .topTrailing)
            .foregroundColor(.white)
        }
    }
}

private struct SidebarIconButton: View {
    let symbol: String
    let active: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: Symbols.valid(symbol) ?? "square")
                .font(.system(size: 16, weight: .semibold))
                .frame(maxWidth: .infinity)
                .frame(height: 40)
                .background(RoundedRectangle(cornerRadius: 10).fill(active ? Theme.accent.opacity(0.35) : Theme.raised))
                .foregroundColor(.white)
        }
    }
}

private struct StatusPill: View {
    let connected: Bool

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(connected ? Theme.ok : Theme.bad)
                .frame(width: 8, height: 8)
            Text(connected ? "Lidhur me USB" : "Pa lidhje")
                .font(.system(size: 12, weight: .semibold))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Capsule().fill((connected ? Theme.ok : Theme.bad).opacity(0.15)))
    }
}

// MARK: - Waiting screen

private struct WaitingView: View {
    let connected: Bool

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: connected ? "checkmark.circle.fill" : (Symbols.valid("cable.connector") ?? "bolt.horizontal.circle"))
                .font(.system(size: 64, weight: .light))
                .foregroundColor(connected ? Theme.ok : Theme.accent)
            Text(connected ? "U lidh! Duke pritur profilet…" : "Lidh iPad-in me kabllo USB")
                .font(.system(size: 26, weight: .bold))
            if !connected {
                VStack(alignment: .leading, spacing: 8) {
                    step(1, "Lidh iPad-in me PC-në me kabllo.")
                    step(2, "Në PC hap “Start USB Deck” (agjenti).")
                    step(3, "Mbaje këtë aplikacion të hapur – lidhet vetë.")
                }
                .padding(.top, 6)
            }
        }
        .foregroundColor(.white)
        .padding(40)
    }

    private func step(_ n: Int, _ text: String) -> some View {
        HStack(spacing: 12) {
            Text("\(n)")
                .font(.system(size: 14, weight: .bold))
                .frame(width: 26, height: 26)
                .background(Circle().fill(Theme.accent))
            Text(text)
                .font(.system(size: 16))
                .foregroundColor(Theme.textDim)
        }
    }
}
