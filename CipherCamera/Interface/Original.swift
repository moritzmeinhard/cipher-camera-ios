import SwiftUI

struct Original: View {
    let data: Data
    let recheck: (PhotoRegion) -> Void
    @State private var turns: Int
    @State private var region: CGRect?
    @State private var drawing: CGRect?
    @State private var preview: CGImage?
    @State private var zoom: CGFloat = 1
    @State private var selecting = false
    @State private var unavailable = false
    @GestureState private var magnification: CGFloat = 1

    init(data: Data, current: PhotoRegion? = nil, recheck: @escaping (PhotoRegion) -> Void) {
        self.data = data
        self.recheck = recheck
        _turns = State(initialValue: current?.turns ?? 0)
        _region = State(initialValue: current?.rect == PhotoRegion.full ? nil : current?.rect)
        _selecting = State(initialValue: current != nil && current?.rect != PhotoRegion.full)
    }

    var body: some View {
        Sheet(title: "Originalfoto") {
            if let preview {
                GeometryReader { geo in
                    let imageSize = CGSize(width: preview.width, height: preview.height)
                    let scale = min(geo.size.width / imageSize.width, geo.size.height / imageSize.height)
                    let fit = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
                    if selecting {
                        let frame = CGRect(x: (geo.size.width - fit.width) / 2, y: (geo.size.height - fit.height) / 2,
                                           width: fit.width, height: fit.height)
                        selectionImage(preview, frame: frame)
                            .accessibilityIdentifier("crop-preview")
                    } else {
                        let z = min(5, max(1, zoom * magnification))
                        ScrollView([.horizontal, .vertical]) {
                            Image(decorative: preview, scale: 1).resizable()
                                .frame(width: fit.width * z, height: fit.height * z)
                                .frame(minWidth: geo.size.width, minHeight: geo.size.height)
                                .accessibilityLabel("Originalfoto")
                        }.defaultScrollAnchor(.center)
                            .simultaneousGesture(
                                MagnifyGesture().updating($magnification) { value, state, _ in state = value.magnification }
                                    .onEnded { zoom = min(5, max(1, zoom * $0.magnification)) }
                            )
                    }
                }
                toolbar
            } else if unavailable {
                ContentUnavailableView("Foto nicht verfügbar", systemImage: "photo")
            } else {
                ProgressView().frame(maxHeight: .infinity)
            }
        }.task(id: turns) {
            let input = data, angle = turns
            let rendered = await Task.detached(priority: .userInitiated) {
                try? PhotoRegion.image(input, turns: angle, limit: 1600)
            }.value
            guard !Task.isCancelled else { return }
            preview = rendered
            unavailable = rendered == nil
        }
    }

    private func selectionImage(_ image: CGImage, frame: CGRect) -> some View {
        ZStack(alignment: .topLeading) {
            Image(decorative: image, scale: 1).resizable()
                .frame(width: frame.width, height: frame.height).offset(x: frame.minX, y: frame.minY)
            if let r = drawing ?? region {
                let box = CGRect(x: frame.minX + r.minX * frame.width, y: frame.minY + r.minY * frame.height,
                                 width: r.width * frame.width, height: r.height * frame.height)
                Path { p in p.addRect(frame); p.addRect(box) }
                    .fill(.black.opacity(0.58), style: FillStyle(eoFill: true))
                    .allowsHitTesting(false)
                Path(box).stroke(.white, lineWidth: 2).shadow(color: .black, radius: 2).allowsHitTesting(false)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 4)
            .onChanged { draw in
                drawing = PhotoRegion.selection(from: draw.startLocation, to: draw.location, in: frame)
            }.onEnded { draw in
                if let new = PhotoRegion.selection(from: draw.startLocation, to: draw.location, in: frame) {
                    region = new
                }
                drawing = nil
            })
    }

    private var toolbar: some View {
        VStack(spacing: 4) {
            if selecting {
                Text(region == nil ? "Ziehe einen Rahmen um den Code." : "Ziehe erneut, um den Rahmen zu ändern.")
                    .font(.footnote).foregroundStyle(Color.quiet)
            }
            HStack(spacing: 12) {
                RoundAction(icon: "rotate.right", label: "Um 90 Grad drehen") {
                    turns = (turns + 1) % 4
                    region = nil
                    drawing = nil
                    zoom = 1
                    preview = nil
                }.accessibilityIdentifier("rotate-original")
                Button(selecting ? "Ganzes Bild" : "Zuschneiden") {
                    if selecting { region = nil }
                    else { zoom = 1 }
                    selecting.toggle()
                }.frame(minHeight: 44).accessibilityIdentifier("crop-toggle")
                Spacer(minLength: 0)
                if selecting || turns != 0 {
                    Button("Erneut prüfen") { recheck(PhotoRegion(rect: region ?? PhotoRegion.full, turns: turns)) }
                        .buttonStyle(.borderedProminent).tint(.white).foregroundStyle(.black)
                        .controlSize(.large).disabled(selecting && region == nil)
                        .accessibilityIdentifier("crop-analyze")
                }
            }
        }.padding(.horizontal, 22).padding(.bottom, 8)
    }
}
