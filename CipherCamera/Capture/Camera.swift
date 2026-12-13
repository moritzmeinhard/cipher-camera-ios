import AVFoundation
import SwiftUI

final class Camera: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate, @unchecked Sendable {
    enum State { case idle, starting, ready, denied, unavailable }
    @Published private(set) var state = State.idle
    @Published private(set) var busy = false
    @Published private(set) var hasFlash = false
    @Published var flashEnabled = false
    @Published private(set) var previewDevice: AVCaptureDevice?
    private var captureRotation: AVCaptureDevice.RotationCoordinator?
    private var configuredDevice: AVCaptureDevice?
    private(set) lazy var session = AVCaptureSession()
    private let queue = DispatchQueue(label: "CipherCamera.capture")
    private lazy var output = AVCapturePhotoOutput()
    private var configured = false
    private var deviceHasFlash = false
    private var requested = false
    private var generation = 0
    private var captureID: Int64?
    // Set on the capture queue; the main actor only reads the immutable request ID before handoff.
    private struct Request: @unchecked Sendable {
        let settings = AVCapturePhotoSettings()
    }
    private var completion: ((Data?) -> Void)?

    @MainActor func start() {
        #if targetEnvironment(simulator)
        state = .unavailable
        #else
        guard !requested else { return }
        requested = true
        generation += 1
        let tick = generation
        state = .starting
        Task {
            let allowed = await AVCaptureDevice.requestAccess(for: .video)
            guard requested, generation == tick else { return }
            guard allowed else {
                state = .denied
                requested = false
                return
            }
            queue.async { [self] in
                if !configured { configured = configure() }
                if configured { session.startRunning() }
                let ready = session.isRunning
                let device = configuredDevice
                let supportsFlash = ready && deviceHasFlash && output.supportedFlashModes.contains(.on)
                DispatchQueue.main.async { [self] in
                    guard requested, generation == tick else { return }
                    if ready, let device {
                        captureRotation = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: nil)
                        previewDevice = device
                    }
                    hasFlash = supportsFlash
                    state = ready ? .ready : .unavailable
                    requested = ready
                }
            }
        }
        #endif
    }

    private func configure() -> Bool {
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
            let input = try? AVCaptureDeviceInput(device: device)
        else { return false }
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.sessionPreset = .photo
        guard session.canAddInput(input) else { return false }
        session.addInput(input)
        guard session.canAddOutput(output) else {
            session.removeInput(input)
            return false
        }
        session.addOutput(output)
        deviceHasFlash = device.hasFlash
        configuredDevice = device
        return true
    }

    @MainActor func stop() {
        guard requested || state != .idle else { return }
        generation += 1
        requested = false
        state = .idle
        captureRotation = nil
        previewDevice = nil
        completion = nil
        captureID = nil
        busy = false
        queue.async { [self] in
            if configured && session.isRunning { session.stopRunning() }
        }
    }

    @MainActor func snap(_ done: @escaping (Data?) -> Void) {
        guard !busy, state == .ready else { return }
        busy = true
        completion = done
        let request = Request()
        let id = request.settings.uniqueID
        captureID = id
        let angle = captureRotation?.videoRotationAngleForHorizonLevelCapture
        let useFlash = flashEnabled && hasFlash
        queue.async { [self] in
            guard session.isRunning else {
                finish(nil, id: id)
                return
            }
            if let angle, let video = output.connection(with: .video), video.isVideoRotationAngleSupported(angle) {
                video.videoRotationAngle = angle
            }
            let settings = request.settings
            if useFlash && output.supportedFlashModes.contains(.on) { settings.flashMode = .on }
            output.capturePhoto(with: settings, delegate: self)
        }
    }

    private func finish(_ bytes: Data?, id: Int64) {
        DispatchQueue.main.async { [self] in
            guard captureID == id else { return }
            captureID = nil
            busy = false
            let callback = completion
            completion = nil
            callback?(bytes)
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?)
    {
        finish(error == nil ? photo.fileDataRepresentation() : nil, id: photo.resolvedSettings.uniqueID)
    }

    func photoOutput(
        _ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings,
        error: Error?
    ) {
        if error != nil { finish(nil, id: resolvedSettings.uniqueID) }
    }
}

final class Preview: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
}

struct Viewfinder: UIViewRepresentable {
    let session: AVCaptureSession
    let device: AVCaptureDevice

    final class Coordinator {
        var rotation: AVCaptureDevice.RotationCoordinator?
        var observation: NSKeyValueObservation?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> Preview {
        let v = Preview()
        v.preview.session = session
        v.preview.videoGravity = .resizeAspect
        let rotation = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: v.preview)
        context.coordinator.rotation = rotation
        context.coordinator.observation = rotation.observe(\.videoRotationAngleForHorizonLevelPreview, options: [.initial, .new]) {
            [weak v] source, _ in
            let angle = source.videoRotationAngleForHorizonLevelPreview
            DispatchQueue.main.async {
                if let connection = v?.preview.connection, connection.isVideoRotationAngleSupported(angle) {
                    connection.videoRotationAngle = angle
                }
            }
        }
        return v
    }

    func updateUIView(_ uiView: Preview, context: Context) {}
}
