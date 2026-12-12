import PhotosUI
import SwiftUI

struct Capture: View {
    @ObservedObject var model: Session
    @ObservedObject var camera: Camera
    @Binding var panel: Panel?
    @State private var item: PhotosPickerItem?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text("Cipher")
                    .font(.title2.weight(.semibold))
                    .tracking(-0.5)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if camera.hasFlash && camera.state == .ready {
                    RoundAction(icon: camera.flashEnabled ? "bolt.fill" : "bolt.slash",
                                label: camera.flashEnabled ? "Blitz ausschalten" : "Blitz einschalten") {
                        camera.flashEnabled.toggle()
                    }.disabled(camera.busy)
                }
                RoundAction(icon: "clock", label: "Verlauf") { panel = .history }
                    .accessibilityIdentifier("history")
                RoundAction(icon: "info", label: "Hinweise") { panel = .help }
            }.padding(.horizontal, 21).padding(.bottom, 12).padding(.top, 6)
            GeometryReader { geo in
                ZStack {
                    Color(white: 0.075)
                    if camera.state == .ready {
                        Viewfinder(session: camera.session)
                    } else {
                        placeholder
                    }
                    if camera.state == .ready {
                        GridLines().stroke(.white.opacity(0.29), lineWidth: 0.6)
                            .accessibilityHidden(true)
                        Brackets().stroke(.white, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                            .shadow(color: .black, radius: 2)
                            .padding(.horizontal, 22).frame(
                                height: min(geo.size.width * 0.68, geo.size.height * 0.8)
                            )
                            .accessibilityHidden(true)
                    }
                }
            }
            controls.padding(.top, 25).padding(.horizontal, 16).padding(.bottom, 12)
        }
        .onChange(of: item) { _, selection in
            guard let selection else { return }
            item = nil
            model.load(selection)
        }
    }

    private var placeholder: some View {
        ScrollView {
            VStack(spacing: 18) {
                Image(systemName: "camera.viewfinder").font(.largeTitle).accessibilityHidden(true)
                switch camera.state {
                case .denied:
                    Text("Kamerazugriff fehlt").font(.title2.bold())
                    Text("Erlaube den Zugriff in den Einstellungen oder wähle ein Foto.")
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        Link("Einstellungen öffnen", destination: url).underline().frame(minHeight: 44)
                    }
                case .unavailable:
                    Text("Die Kamera ist nicht verfügbar. Du kannst ein Foto auswählen oder Text eingeben.")
                    #if !targetEnvironment(simulator)
                    Button("Kamera erneut versuchen") { camera.start() }.frame(minHeight: 44)
                    #endif
                case .idle, .starting:
                    ProgressView().accessibilityLabel("Kamera startet")
                case .ready: EmptyView()
                }
            }.padding(24).multilineTextAlignment(.center).frame(maxWidth: .infinity)
        }.defaultScrollAnchor(.center)
    }

    private var controls: some View {
        HStack(alignment: .top, spacing: 4) {
            PhotosPicker(selection: $item, matching: .images, preferredItemEncoding: .current) {
                control("Foto", icon: "photo.on.rectangle")
            }.frame(maxWidth: .infinity).accessibilityLabel("Foto auswählen")
            Button {
                camera.snap { model.photo($0) }
            } label: {
                VStack(spacing: 10) {
                    ZStack {
                        Circle().strokeBorder(.white, lineWidth: 2.5)
                        Circle().fill(.white).padding(7)

                    }.frame(width: 86, height: 86)
                    Text("Aufnehmen").font(.footnote.weight(.semibold))
                }
            }.frame(maxWidth: .infinity).disabled(camera.busy || camera.state != .ready)
                .accessibilityIdentifier("shutter").accessibilityLabel("Aufnehmen")
            Button {
                camera.stop()
                panel = .edit
            } label: {
                control("Text", icon: "text.cursor")
            }.frame(maxWidth: .infinity).accessibilityIdentifier("input")
        }.multilineTextAlignment(.center)
    }

    private func control(_ title: String, icon: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 24, weight: .regular))
                .frame(width: 54, height: 54).frame(height: 86)
            Text(title).font(.footnote).foregroundStyle(Color.quiet)
        }.contentShape(Rectangle())
    }
}

struct Brackets: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        for x in [rect.minX, rect.maxX] {
            for y in [rect.minY, rect.maxY] {
                path.move(to: CGPoint(x: x + (x == rect.minX ? 22 : -22), y: y))
                path.addLine(to: CGPoint(x: x, y: y))
                path.addLine(to: CGPoint(x: x, y: y + (y == rect.minY ? 22 : -22)))
            }
        }
        return path
    }
}

struct GridLines: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        for f in [CGFloat(1) / 3, CGFloat(2) / 3] {
            path.move(to: CGPoint(x: rect.width * f, y: 0))
            path.addLine(to: CGPoint(x: rect.width * f, y: rect.height))
            path.move(to: CGPoint(x: 0, y: rect.height * f))
            path.addLine(to: CGPoint(x: rect.width, y: rect.height * f))
        }
        return path
    }
}
