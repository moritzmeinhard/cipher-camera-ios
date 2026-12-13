import PhotosUI
import SwiftUI

struct Capture: View {
    @ObservedObject var model: Session
    @ObservedObject var camera: Camera
    @Binding var panel: Panel?
    @State private var item: PhotosPickerItem?

    var body: some View {
        GeometryReader { geo in
            let landscape = geo.size.width > geo.size.height
            VStack(spacing: 0) {
                header.padding(.horizontal, 21).padding(.bottom, landscape ? 0 : 12).padding(.top, 6)
                if landscape {
                    HStack(spacing: 8) {
                        preview
                        controls(landscape: true).frame(width: 92)
                    }.padding(.trailing, 10)
                } else {
                    preview
                    controls(landscape: false).padding(.top, 25).padding(.horizontal, 16).padding(.bottom, 12)
                }
            }
        }
        .onChange(of: item) { _, selection in
            guard let selection else { return }
            item = nil
            model.load(selection)
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Text("Cipher").font(.title2.weight(.semibold)).tracking(-0.5).accessibilityAddTraits(.isHeader)
            Spacer()
            if camera.hasFlash && camera.state == .ready {
                RoundAction(icon: camera.flashEnabled ? "bolt.fill" : "bolt.slash",
                            label: camera.flashEnabled ? "Blitz ausschalten" : "Blitz einschalten") {
                    camera.flashEnabled.toggle()
                }.disabled(camera.busy)
            }
            RoundAction(icon: "clock", label: "Verlauf") { panel = .history }.accessibilityIdentifier("history")
            RoundAction(icon: "info", label: "Hinweise") { panel = .help }
        }
    }

    private var preview: some View {
        ZStack {
            Color(white: 0.075)
            if camera.state == .ready, let device = camera.previewDevice {
                Viewfinder(session: camera.session, device: device)
            } else {
                placeholder
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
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

    private func controls(landscape: Bool) -> some View {
        let layout = landscape ? AnyLayout(VStackLayout(spacing: 4)) : AnyLayout(HStackLayout(alignment: .top, spacing: 4))
        let diameter: CGFloat = landscape ? 58 : 86
        return layout {
            PhotosPicker(selection: $item, matching: .images, preferredItemEncoding: .current) {
                control("Foto", icon: "photo.on.rectangle", compact: landscape)
            }.frame(maxWidth: .infinity).accessibilityLabel("Foto auswählen")
            Button {
                camera.snap { model.photo($0) }
            } label: {
                VStack(spacing: 10) {
                    ZStack {
                        Circle().strokeBorder(.white, lineWidth: 2.5)
                        Circle().fill(.white).padding(7)

                    }.frame(width: diameter, height: diameter)
                    Text("Aufnehmen").font(.footnote.weight(.semibold))
                }
            }.frame(maxWidth: .infinity).disabled(camera.busy || camera.state != .ready)
                .accessibilityIdentifier("shutter").accessibilityLabel("Aufnehmen")
            Button {
                camera.stop()
                panel = .edit
            } label: {
                control("Text", icon: "text.cursor", compact: landscape)
            }.frame(maxWidth: .infinity).accessibilityIdentifier("input")
        }.multilineTextAlignment(.center)
    }

    private func control(_ title: String, icon: String, compact: Bool) -> some View {
        VStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 24, weight: .regular))
                .frame(width: 54, height: 54).frame(height: compact ? 44 : 86)
            Text(title).font(.footnote).foregroundStyle(Color.quiet)
        }.contentShape(Rectangle())
    }
}
