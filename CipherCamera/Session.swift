import PhotosUI
import SwiftUI

@MainActor final class Session: ObservableObject {
    enum Stage { case capture, reading, result }
    @Published var stage = Stage.capture
    @Published var problem: String?
    @Published var original: Data?
    @Published private(set) var photoRegion: PhotoRegion?
    @Published var raw = ""
    @Published var input = ""
    @Published var report = Report(status: .empty)
    @Published var scanNeedsReview = false
    @Published var photoReadings: [String] = []
    @Published var savedID: UUID?
    let history = ScanHistory()
    private var job: Task<Void, Never>?
    private var analysis: Task<Report, Never>?
    let camera = Camera()

    func reset() {
        job?.cancel()
        analysis?.cancel()
        camera.stop()
        problem = nil
        original = nil
        photoRegion = nil
        scanNeedsReview = false
        photoReadings = []
        savedID = nil
        raw = ""
        input = ""
        report = Report(status: .empty)
        stage = .capture
    }

    func photo(_ data: Data?, region: PhotoRegion? = nil) {
        guard let data else {
            problem = "Das Foto konnte nicht geladen werden. Wähle ein anderes Bild oder gib den Text ein."
            return
        }
        job?.cancel()
        analysis?.cancel()
        camera.stop()
        problem = nil
        scanNeedsReview = false
        photoReadings = []
        savedID = nil
        raw = ""
        input = ""
        original = data
        photoRegion = region
        stage = .reading
        job = Task {
            do {
                let worker = Task.detached(priority: .userInitiated) {
                    let scanned = try region?.data(from: data) ?? data
                    try Task.checkCancellation()
                    return try Recognition.scan(scanned)
                }
                let scan = try await withTaskCancellationHandler(operation: { try await worker.value },
                                                                 onCancel: { worker.cancel() })
                guard !Task.isCancelled else { return }
                raw = scan.asRead
                photoReadings = scan.alternatives
                scanNeedsReview = scan.needsReview
                evaluate(scan.text, automatic: true)
            } catch {
                guard !Task.isCancelled else { return }
                report = Report(status: .empty)
                stage = .result
                problem = "Die Texterkennung ist fehlgeschlagen. Du kannst den Text selbst eingeben."
            }
        }
    }

    func load(_ item: PhotosPickerItem) {
        camera.stop()
        stage = .reading
        job = Task {
            let data = try? await item.loadTransferable(type: Data.self)
            guard !Task.isCancelled else { return }
            if data == nil { stage = .capture }
            photo(data)
        }
    }

    func evaluate(_ text: String, automatic: Bool = false) {
        if !automatic { scanNeedsReview = false }
        camera.stop()
        stage = .reading
        input = text
        savedID = nil
        let work = Task.detached(priority: .userInitiated) { Decoder.analyze(text) }
        analysis = work
        job = Task {
            let result = await work.value
            guard !Task.isCancelled else { return }
            report = result
            stage = .result
        }
    }
}
