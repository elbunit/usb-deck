import SwiftUI
import UIKit

/// "Webfaqet": a floating round button you can drag anywhere on the iPad (it remembers where).
/// Tap it -> a popup with your websites; tap a site -> it opens in Chrome on the PC
/// (new tab if Chrome is already open).
struct SitesBubble: View {
    @EnvironmentObject var conn: Connection
    // position as a fraction of the screen, so it survives rotation / size changes
    @AppStorage("usbdeck.sitesBubbleX") private var fx: Double = 0.93
    @AppStorage("usbdeck.sitesBubbleY") private var fy: Double = 0.72
    @State private var drag: CGSize = .zero
    @State private var dragging = false
    @State private var open = false
    @State private var pressed: String?

    private let size: CGFloat = 54
    private let popupWidth: CGFloat = 360

    var body: some View {
        GeometryReader { geo in
            let W = geo.size.width, H = geo.size.height
            let center = clamp(CGPoint(x: CGFloat(fx) * W + drag.width, y: CGFloat(fy) * H + drag.height), in: geo.size)

            ZStack(alignment: .topLeading) {
                if open {
                    Color.black.opacity(0.3)
                        .ignoresSafeArea()
                        .onTapGesture { withAnimation(.easeOut(duration: 0.15)) { open = false } }
                    popup
                        .frame(width: popupWidth)
                        .fixedSize(horizontal: false, vertical: true)
                        .position(popupPosition(for: center, in: geo.size))
                        .transition(.scale(scale: 0.85).combined(with: .opacity))
                }

                bubble
                    .position(center)
                    .gesture(
                        DragGesture(minimumDistance: 4)
                            .onChanged { v in
                                dragging = true
                                drag = v.translation
                            }
                            .onEnded { v in
                                let end = clamp(CGPoint(x: CGFloat(fx) * W + v.translation.width,
                                                        y: CGFloat(fy) * H + v.translation.height), in: geo.size)
                                fx = Double(end.x / max(W, 1))
                                fy = Double(end.y / max(H, 1))
                                drag = .zero
                                DispatchQueue.main.async { dragging = false }
                            }
                    )
                    .simultaneousGesture(
                        TapGesture().onEnded {
                            guard !dragging else { return }
                            if !open { conn.requestSites() }
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { open.toggle() }
                        }
                    )
            }
        }
    }

    private var bubble: some View {
        ZStack {
            Circle()
                .fill(LinearGradient(colors: [Color(red: 0.25, green: 0.55, blue: 1), Color(red: 0.45, green: 0.35, blue: 1)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
            Circle().strokeBorder(Color.white.opacity(0.35), lineWidth: 1.5)
            Image(systemName: open ? "xmark" : "globe")
                .font(.system(size: 22, weight: .bold))
                .foregroundColor(.white)
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(0.45), radius: dragging ? 16 : 8, y: dragging ? 8 : 3)
        .scaleEffect(dragging ? 1.12 : 1)
        .opacity(open || dragging ? 1 : 0.88)
        .animation(.easeOut(duration: 0.15), value: dragging)
    }

    private var popup: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "globe").foregroundColor(Color(red: 0.35, green: 0.65, blue: 1))
                Text("Webfaqet").font(.system(size: 18, weight: .bold))
                Spacer()
                Button { conn.requestSites() } label: {
                    Image(systemName: "arrow.clockwise").font(.system(size: 15, weight: .semibold))
                }
            }
            if conn.sites.isEmpty {
                Text("Shtoji te editori në PC › 🌐 Webfaqet. Hapen në Chrome – në tab të ri nëse Chrome është i hapur.")
                    .font(.system(size: 12))
                    .foregroundColor(Theme.textDim)
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 10)], spacing: 10) {
                        ForEach(conn.sites) { site in tile(site) }
                    }
                }
                .frame(maxHeight: 360)
            }
            Text("Tërhiq butonin 🌐 ku të duash në ekran.")
                .font(.system(size: 10))
                .foregroundColor(Theme.textDim)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.panel))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.stroke, lineWidth: 1))
        .shadow(color: .black.opacity(0.5), radius: 20, y: 6)
        .foregroundColor(.white)
    }

    private func tile(_ site: SiteItem) -> some View {
        Button {
            pressed = site.id
            conn.openSite(site.id)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                pressed = nil
                withAnimation(.easeOut(duration: 0.15)) { open = false }
            }
        } label: {
            VStack(spacing: 8) {
                Group {
                    if let b64 = site.icon, !b64.isEmpty, let data = Data(base64Encoded: b64), let img = UIImage(data: data) {
                        Image(uiImage: img)
                            .resizable()
                            .interpolation(.high)
                            .aspectRatio(contentMode: .fit)
                            .padding(4)
                            .background(RoundedRectangle(cornerRadius: 9).fill(Color.white.opacity(0.92)))
                    } else {
                        Text(String(site.name.prefix(1)).uppercased())
                            .font(.system(size: 20, weight: .heavy))
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(RoundedRectangle(cornerRadius: 9).fill(Theme.accent))
                    }
                }
                .frame(width: 38, height: 38)
                Text(site.name)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
            .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Theme.raised))
            .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(pressed == site.id ? Theme.accent : Theme.stroke, lineWidth: pressed == site.id ? 2 : 1))
            .scaleEffect(pressed == site.id ? 0.94 : 1)
            .animation(.easeOut(duration: 0.12), value: pressed)
            .foregroundColor(.white)
        }
        .buttonStyle(.plain)
    }

    // MARK: geometry

    private func clamp(_ p: CGPoint, in s: CGSize) -> CGPoint {
        let m = size / 2 + 6
        return CGPoint(x: min(max(p.x, m), s.width - m), y: min(max(p.y, m), s.height - m))
    }

    /// Popup next to the bubble, on the side with more room, kept inside the screen.
    private func popupPosition(for c: CGPoint, in s: CGSize) -> CGPoint {
        let estH: CGFloat = conn.sites.isEmpty ? 140 : min(460, 120 + CGFloat((conn.sites.count + 2) / 3) * 92)
        let goLeft = c.x > s.width / 2
        var x = goLeft ? c.x - size / 2 - 12 - popupWidth / 2 : c.x + size / 2 + 12 + popupWidth / 2
        var y = c.y
        x = min(max(x, popupWidth / 2 + 8), s.width - popupWidth / 2 - 8)
        y = min(max(y, estH / 2 + 8), s.height - estH / 2 - 8)
        return CGPoint(x: x, y: y)
    }
}
