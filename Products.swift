import SwiftUI
import UIKit

/// "Produktet": the product images from the server (e.g. X:\INTERNETI MATERIALE\Produkte PNG),
/// searchable by name. One tap imports the product into the open After Effects / Premiere project.
struct ProductsView: View {
    @EnvironmentObject var conn: Connection
    @AppStorage("usbdeck.productsTimeline") private var toTimeline = true
    @State private var query = ""
    @State private var category = ""
    @State private var flashed: String?
    @State private var searchWork: DispatchWorkItem?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Text("Produktet").font(.system(size: 22, weight: .bold))
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundColor(Theme.textDim)
                    TextField("Kërko produktin… (p.sh. fshesë, tenxhere)", text: $query)
                        .disableAutocorrection(true)
                        .autocapitalization(.none)
                        .onChange(of: query) { _ in scheduleSearch() }
                    if !query.isEmpty {
                        Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundColor(Theme.textDim) }
                    }
                }
                .padding(.horizontal, 12).padding(.vertical, 9)
                .background(RoundedRectangle(cornerRadius: 12).fill(Theme.raised))
                Toggle(isOn: $toTimeline) {
                    Text("Edhe në timeline").font(.system(size: 13, weight: .semibold))
                }
                .toggleStyle(SwitchToggleStyle(tint: Theme.accent))
                .fixedSize()
                Button { conn.reindexProducts() } label: {
                    Image(systemName: "arrow.clockwise").font(.system(size: 18, weight: .semibold))
                }
            }

            if !conn.productCategories.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        chip("Të gjitha", "", conn.productCount)
                        ForEach(conn.productCategories, id: \.name) { c in chip(c.name, c.name, c.count) }
                    }
                }
            }

            HStack {
                Text(conn.productIndexing && conn.productCount == 0 ? "Po lexoj produktet nga serveri…"
                     : "\(conn.productTotal) produkte" + (query.isEmpty ? "" : " për “\(query)”"))
                    .font(.system(size: 12)).foregroundColor(Theme.textDim)
                if conn.productIndexing { ProgressView().scaleEffect(0.7) }
                Spacer()
            }

            if conn.products.isEmpty {
                Spacer()
                VStack(spacing: 10) {
                    Image(systemName: "shippingbox").font(.system(size: 44)).foregroundColor(Theme.textDim)
                    Text(conn.productFolders.isEmpty ? "Asnjë folder produktesh" : "Asnjë produkt i gjetur")
                        .font(.system(size: 18, weight: .bold))
                    Text(conn.productFolders.isEmpty
                         ? "Shto folderin e produkteve te 📁 Folders (p.sh. “Produkte PNG”) ose te editori › ⚙ Cilësimet › Produktet."
                         : "Folderat: " + conn.productFolders.joined(separator: " · "))
                        .font(.system(size: 12)).foregroundColor(Theme.textDim)
                        .multilineTextAlignment(.center).frame(maxWidth: 560)
                }
                .frame(maxWidth: .infinity)
                Spacer()
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 12)], spacing: 12) {
                        ForEach(conn.products) { p in
                            tile(p)
                                .onAppear {
                                    if p.id == conn.products.last?.id && conn.products.count < conn.productTotal {
                                        conn.searchProducts(query, category: category, offset: conn.products.count)
                                    }
                                }
                        }
                    }
                    .padding(.bottom, 8)
                }
            }
        }
        .padding(16)
        .foregroundColor(.white)
        .onAppear { conn.searchProducts(query, category: category) }
    }

    private func scheduleSearch() {
        searchWork?.cancel()
        let q = query, c = category
        let work = DispatchWorkItem { conn.searchProducts(q, category: c) }
        searchWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
    }

    private func chip(_ title: String, _ value: String, _ count: Int) -> some View {
        Button {
            category = value
            conn.searchProducts(query, category: value)
        } label: {
            Text("\(title) \(count)")
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(1)
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(Capsule().fill(category == value ? Theme.accent : Theme.raised))
                .foregroundColor(.white)
        }
    }

    private func tile(_ p: ProductItem) -> some View {
        Button {
            flashed = p.id
            conn.importProduct(p.path, timeline: toTimeline)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { if flashed == p.id { flashed = nil } }
        } label: {
            VStack(spacing: 0) {
                ZStack {
                    ProductChecker()
                    if let b64 = p.thumb, let data = Data(base64Encoded: b64), let img = UIImage(data: data) {
                        Image(uiImage: img).resizable().aspectRatio(contentMode: .fit).padding(8)
                    } else {
                        VStack(spacing: 4) {
                            Image(systemName: "photo").font(.system(size: 26))
                            Text(p.ext.uppercased()).font(.system(size: 10, weight: .heavy))
                        }
                        .foregroundColor(Theme.textDim)
                    }
                }
                .frame(height: 120)
                .clipped()
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.name).font(.system(size: 12, weight: .semibold)).lineLimit(2)
                    if !p.folder.isEmpty {
                        Text(p.folder).font(.system(size: 10)).foregroundColor(Theme.textDim).lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 9).padding(.vertical, 7)
            }
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.raised))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(flashed == p.id ? Theme.accent : Theme.stroke, lineWidth: flashed == p.id ? 3 : 1))
            .scaleEffect(flashed == p.id ? 0.96 : 1)
            .animation(.easeOut(duration: 0.12), value: flashed)
            .foregroundColor(.white)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button { conn.importProduct(p.path, timeline: true) } label: {
                Label("Importo dhe vendose në timeline", systemImage: "rectangle.stack.badge.plus")
            }
            Button { conn.importProduct(p.path, timeline: false) } label: {
                Label("Vetëm importo në projekt", systemImage: "tray.and.arrow.down")
            }
            Button { conn.revealDownload(p.path) } label: { Label("Shfaqe në folder", systemImage: "folder") }
            Button { conn.openDownload(p.path) } label: { Label("Hape në PC", systemImage: "arrow.up.forward.app") }
        }
    }
}

/// Light checkerboard behind transparent PNGs.
private struct ProductChecker: View {
    var body: some View {
        Canvas { ctx, size in
            let s: CGFloat = 10
            for y in stride(from: 0, to: size.height, by: s) {
                for x in stride(from: 0, to: size.width, by: s) where (Int(x / s) + Int(y / s)) % 2 == 0 {
                    ctx.fill(Path(CGRect(x: x, y: y, width: s, height: s)), with: .color(Color.white.opacity(0.06)))
                }
            }
        }
        .background(Color.black.opacity(0.35))
    }
}
