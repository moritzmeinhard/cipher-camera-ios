import AVFoundation
import SwiftUI

final class Camera: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate, @unchecked Sendable {
    enum State { case idle, starting, ready, denied, unavailable }
    @Published private(set) var state = State.idle
    @Published private(set) var busy = false
    private(set) lazy var session = AVCaptureSession()
    private let queue = DispatchQueue(label: "CipherCamera.capture")
    private lazy var output = AVCapturePhotoOutput()
    private var configured = false
    private var requested = false
    private var completion: ((Data?) -> Void)?

    @MainActor func start() {
        guard !requested else { return }
        requested = true
        state = .starting
        Task {
            let allowed = await AVCaptureDevice.requestAccess(for: .video)
            guard requested else { return }
            guard allowed else {
                state = .denied
                requested = false
                return
            }
            queue.async { [self] in
                if !configured { configured = configure() }
                if configured { session.startRunning() }
                let ready = session.isRunning
                DispatchQueue.main.async { [self] in
                    guard requested else { return }
                    state = ready ? .ready : .unavailable
                    requested = ready
                }
            }
        }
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
        if let connection = output.connection(with: .video), connection.isVideoRotationAngleSupported(90) {
            connection.videoRotationAngle = 90
        }
        return true
    }

    @MainActor func stop() {
        requested = false
        state = .idle
        completion = nil
        queue.async { [self] in
            if configured && session.isRunning { session.stopRunning() }
        }
    }

    @MainActor func snap(_ done: @escaping (Data?) -> Void) {
        guard !busy, state == .ready else { return }
        busy = true
        completion = done
        queue.async { [self] in
            guard session.isRunning else {
                finish(nil)
                return
            }
            output.capturePhoto(with: AVCapturePhotoSettings(), delegate: self)
        }
    }

    private func finish(_ bytes: Data?) {
        DispatchQueue.main.async { [self] in
            busy = false
            let callback = completion
            completion = nil
            callback?(bytes)
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?)
    {
        finish(error == nil ? photo.fileDataRepresentation() : nil)
    }

    func photoOutput(
        _ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings,
        error: Error?
    ) {
        if error != nil { finish(nil) }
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
