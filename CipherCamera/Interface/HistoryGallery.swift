import ImageIO
import SwiftUI

struct HistoryGallery: View {
    @ObservedObject var history: ScanHistory
    let recheck: (Data, PhotoRegion) -> Void
    let resume: (Data, SavedScan) -> Void
    @State private var selection: SavedScan?
    @State private var pendingDelete: SavedScan?
    @State private var deletionError = false

    var body: some View {
        Sheet(title: "Verlauf") {
            if history.unavailable {
                ContentUnavailableView("Verlauf nicht verfügbar", systemImage: "exclamationmark.circle")
            } else if history.scans.isEmpty {
                ContentUnavailableView(
                    "Noch keine Scans", systemImage: "photo.on.rectangle",
                    description: Text("Speichere eine Auswertung, um Foto und Lösung hier wiederzufinden.")
                )
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 142), spacing: 14)], spacing: 16) {
                        ForEach(history.scans) { scan in
                            Button { selection = scan } label: { card(scan) }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button("Löschen", systemImage: "trash", role: .destructive) {
                                        pendingDelete = scan
                                    }
                                }
                        }
                    }.padding(20)
                }
            }
        }
        .onAppear { history.reload() }
        .fullScreenCover(item: $selection) { entry in
            SavedScanDetail(scan: entry, url: history.photo(for: entry), delete: {
                selection = nil
                pendingDelete = entry
            }, recheck: recheck, resume: resume).privacyCover()
        }
        .alert("Scan löschen?", isPresented: Binding(
            get: { pendingDelete != nil && selection == nil },
            set: { if !$0 { pendingDelete = nil } }
        ), presenting: pendingDelete) { scan in
            Button("Löschen", role: .destructive) {
                do { try history.delete(scan) }
                catch { deletionError = true }
            }
            Button("Abbrechen", role: .cancel) {}
        } message: { _ in
            Text("Foto und Auswertung werden aus Cipher entfernt.")
        }
        .alert("Scan konnte nicht gelöscht werden", isPresented: $deletionError) {
            Button("OK", role: .cancel) {}
        }
    }

    private func card(_ scan: SavedScan) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Color(white: 0.1).frame(height: 110).overlay {
                ScanThumbnail(url: history.photo(for: scan))
            }.clipped()
            Text(scan.plaintext).lineLimit(2).font(.headline)
            Text(scan.method).lineLimit(1).font(.caption).foregroundStyle(Color.quiet)
            Text(scan.date, format: .dateTime.day().month().year())
                .font(.caption).foregroundStyle(Color.quiet)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct ScanThumbnail: View {
    let url: URL
    @State private var image: UIImage?
    var body: some View {
        GeometryReader { geo in
            ZStack {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height).clipped()
                } else {
                    Image(systemName: "photo").foregroundStyle(Color.quiet)
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }.accessibilityHidden(true).task(id: url) {
            let path = url
            let rendered = await Task.detached(priority: .utility) {
                guard let source = CGImageSourceCreateWithURL(path as CFURL, nil) else { return nil as CGImage? }
                let options: [CFString: Any] = [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceThumbnailMaxPixelSize: 480,
                ]
                return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
            }.value
            if !Task.isCancelled { image = rendered.map { UIImage(cgImage: $0) } }
        }
    }
}

private struct SavedScanDetail: View {
    let scan: SavedScan
    let url: URL
    let delete: () -> Void
    let recheck: (Data, PhotoRegion) -> Void
    let resume: (Data, SavedScan) -> Void
    @State private var data: Data?
    @State private var showOriginal = false
    var body: some View {
        Sheet(title: "Gespeicherter Scan") {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if data != nil {
                        Button { showOriginal = true } label: {
                            ScanThumbnail(url: url).frame(height: 230).clipped()
                        }.buttonStyle(.plain).accessibilityLabel("Originalfoto ansehen")
                    }
                    Text(scan.plaintext).font(.largeTitle.bold()).textSelection(.enabled)
                    Text(scan.method).font(.subheadline.monospaced())
                    Text(scan.date, format: .dateTime.day().month().year().hour().minute())
                        .font(.subheadline).foregroundStyle(Color.quiet)
                    DisclosureGroup("Ausgangstext") { Text(scan.source).textSelection(.enabled) }
                    if let data {
                        Button(scan.confirmedMethod == nil ? "Mit Schlüssel prüfen" : "Schlüssel oder Verfahren ändern",
                               systemImage: "key") { resume(data, scan) }
                            .frame(minHeight: 44).accessibilityIdentifier("resume-key-analysis")
                    }
                    Button("Scan löschen", systemImage: "trash", action: delete)
                        .frame(minHeight: 44)
                }.frame(maxWidth: .infinity, alignment: .leading).padding(22)
            }
        }
        .task {
            let path = url
            data = await Task.detached(priority: .utility) { try? Data(contentsOf: path) }.value
        }
        .fullScreenCover(isPresented: $showOriginal) {
            if let data {
                Original(data: data) { region in
                    showOriginal = false
                    recheck(data, region)
                }.privacyCover()
            }
        }
    }
}
