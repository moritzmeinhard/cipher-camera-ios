import PhotosUI
import SwiftUI

struct Capture: View {
    @ObservedObject var model: Session
    @ObservedObject var camera: Camera
    @Binding var panel: Panel?
    @State private var item: PhotosPickerItem?

    private var simulation: Bool {
        #if targetEnvironment(simulator)
            return true
        #else
            return false
        #endif
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "viewfinder").font(.title2).overlay {
                    Circle().fill(Color.signal).frame(width: 6)
                }
                Text("Cipher Camera").font(.headline)
                Spacer()
                RoundAction(icon: "info", label: "Hinweise und Demo") { panel = .help }
            }.padding(.horizontal, 21).padding(.bottom, 12).padding(.top, 6)
            GeometryReader { geo in
                ZStack {
                    Color(white: 0.075)
                    if simulation, let data = model.example, let image = UIImage(data: data) {
                        Image(uiImage: image).resizable().scaledToFill()
                            .frame(width: geo.size.width, height: geo.size.height).clipped()
                            .accessibilityLabel("Beispielfoto mit einer verschlüsselten Notiz")
                    } else if camera.state == .ready {
                        Viewfinder(session: camera.session)
                    } else {
                        placeholder
                    }
                    if simulation || camera.state == .ready {
                        GridLines().stroke(.white.opacity(0.29), lineWidth: 0.6)
                            .accessibilityHidden(true)
                        Brackets().stroke(.white, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                            .shadow(color: .black, radius: 2)
                            .padding(.horizontal, 22).frame(
                                height: min(geo.size.width * 0.68, geo.size.height * 0.8)
                            )
                            .accessibilityHidden(true)
                        if simulation {
                            VStack {
                                Spacer()
                                Label("Beispielfoto", systemImage: "photo")
                                    .font(.subheadline.monospaced()).padding(.horizontal, 14).padding(.vertical, 8)
                                    .background(.black).padding(.bottom, 18)
                            }
                        }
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
                    Text("Die Kamera ist gerade nicht verfügbar. Versuche es erneut oder wähle ein Foto.")
                case .starting: ProgressView()
                default:
                    Text("Rätselcode erfassen").font(.title2.bold())
                    Text("Starte die Kamera oder wähle ein Foto. Die Auswertung läuft direkt auf dem iPhone.")
                        .foregroundStyle(Color.quiet)
                }
                Button("Beispielfoto testen") { model.photo(model.example, example: true) }
                    .underline().frame(minHeight: 44)
            }.padding(24).multilineTextAlignment(.center).frame(maxWidth: .infinity)
        }.defaultScrollAnchor(.center)
    }

    private var controls: some View {
        let title = simulation ? "Scannen" : (camera.state == .ready ? "Aufnehmen" : "Kamera")
        return HStack(alignment: .top, spacing: 4) {
            PhotosPicker(selection: $item, matching: .images, preferredItemEncoding: .current) {
                control("Foto", icon: "photo.on.rectangle")
            }.frame(maxWidth: .infinity).accessibilityLabel("Foto auswählen")
            Button {
                if simulation {
                    model.photo(model.example, example: true)
                } else if camera.state == .ready {
                    camera.snap { model.photo($0) }
                } else {
                    camera.start()
                }
            } label: {
                VStack(spacing: 10) {
                    ZStack {
                        Circle().strokeBorder(.white, lineWidth: 2.5)
                        Circle().fill(.white).padding(7)
                        if !simulation && camera.state != .ready {
                            Image(systemName: "camera").font(.title2).foregroundStyle(.black)
                        }
                    }.frame(width: 86, height: 86)
                    Text(title).font(.footnote.weight(.semibold))
                }
            }.frame(maxWidth: .infinity).disabled(camera.busy || camera.state == .starting)
                .accessibilityIdentifier("shutter").accessibilityLabel(simulation ? "Beispielfoto scannen" : title)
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
