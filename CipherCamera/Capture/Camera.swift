import AVFoundation
import SwiftUI

final class Camera: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate, @unchecked Sendable {
    enum State { case idle, starting, ready, denied, unavailable }
    @Published private(set) var state = State.idle
    @Published private(set) var busy = false
    @Published private(set) var hasFlash = false
    @Published var flashEnabled = false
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
                let supportsFlash = ready && deviceHasFlash && output.supportedFlashModes.contains(.on)
                DispatchQueue.main.async { [self] in
                    guard requested, generation == tick else { return }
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
        if let connection = output.connection(with: .video), connection.isVideoRotationAngleSupported(90) {
            connection.videoRotationAngle = 90
        }
        return true
    }

    @MainActor func stop() {
        guard requested || state != .idle else { return }
        generation += 1
        requested = false
        state = .idle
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
        let useFlash = flashEnabled && hasFlash
        queue.async { [self] in
            guard session.isRunning else {
                finish(nil, id: id)
                return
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
    func makeUIView(context: Context) -> Preview {
        let v = Preview()
        v.preview.session = session
        v.preview.videoGravity = .resizeAspectFill
        if let connection = v.preview.connection, connection.isVideoRotationAngleSupported(90) {
            connection.videoRotationAngle = 90
        }
        return v
    }

    func updateUIView(_ uiView: Preview, context: Context) {}
}
