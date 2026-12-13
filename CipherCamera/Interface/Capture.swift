import PhotosUI
import SwiftUI

struct Capture: View {
    @ObservedObject var model: Session
    @ObservedObject var camera: Camera
    @Binding var panel: Panel?
    @State private var item: PhotosPickerItem?
    @State private var controlDegrees = 0

    static func controlRotation(for orientation: UIDeviceOrientation) -> Int? {
        switch orientation {
        case .portrait: return 0
        case .landscapeLeft: return 90
        case .landscapeRight: return -90
        case .portraitUpsideDown: return 180
        default: return nil
        }
    }

    private func updateOrientation() {
        guard let degrees = Self.controlRotation(for: UIDevice.current.orientation) else { return }
        withAnimation(.easeInOut(duration: 0.18)) { controlDegrees = degrees }
    }

    var body: some View {
        VStack(spacing: 0) {
            header.padding(.horizontal, 21).padding(.bottom, 12).padding(.top, 6)
            preview
            controls.padding(.top, 25).padding(.horizontal, 16).padding(.bottom, 12)
        }
        .onAppear {
            UIDevice.current.beginGeneratingDeviceOrientationNotifications()
            updateOrientation()
        }
        .onDisappear { UIDevice.current.endGeneratingDeviceOrientationNotifications() }
        .onReceive(NotificationCenter.default.publisher(for: UIDevice.orientationDidChangeNotification)) { _ in
            updateOrientation()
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
                }.disabled(camera.busy).rotationEffect(.degrees(Double(controlDegrees)))
            }
            RoundAction(icon: "clock", label: "Verlauf") { panel = .history }.accessibilityIdentifier("history").rotationEffect(.degrees(Double(controlDegrees)))
            RoundAction(icon: "info", label: "Hinweise") { panel = .help }
                .rotationEffect(.degrees(Double(controlDegrees)))
        }
    }

    private var preview: some View {
        GeometryReader { viewport in
            ZStack {
                Color.black
                if camera.state == .ready {
                    Viewfinder(session: camera.session)
                    ThirdsGrid().stroke(.white.opacity(0.27), lineWidth: 0.6)
                        .allowsHitTesting(false).accessibilityHidden(true)
                } else {
                    placeholder
                }
            }
            .frame(width: viewport.size.width, height: viewport.size.height)
            .clipped()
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
                        .scaleEffect(abs(controlDegrees) == 90 ? 0.83 : 1)
                        .rotationEffect(.degrees(Double(controlDegrees)))
                        .frame(height: 44)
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
                .rotationEffect(.degrees(Double(controlDegrees))).frame(height: 44)
        }.contentShape(Rectangle())
    }
}

private struct ThirdsGrid: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        for fraction in [CGFloat(1) / 3, CGFloat(2) / 3] {
            let x = rect.minX + rect.width * fraction
            let y = rect.minY + rect.height * fraction
            path.move(to: CGPoint(x: x, y: rect.minY))
            path.addLine(to: CGPoint(x: x, y: rect.maxY))
            path.move(to: CGPoint(x: rect.minX, y: y))
            path.addLine(to: CGPoint(x: rect.maxX, y: y))
        }
        return path
    }
}
