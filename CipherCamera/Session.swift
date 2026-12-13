import PhotosUI
import SwiftUI

/// Session-only input; never encoded in the history.
struct KeyInputDraft {
    let value: String
    let method: Decoder.ManualGroup
    let period: Int?
}

@MainActor final class Session: ObservableObject {
    enum Stage { case capture, reading, keyChoice, result }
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
    @Published private(set) var confirmedReading: Reading?
    @Published var historySaveFailed = false
    private(set) var keyDraft: KeyInputDraft?
    let history: ScanHistory
    private var job: Task<Void, Never>?
    private var analysis: Task<Report, Never>?
    let camera = Camera()

    init(history: ScanHistory? = nil) { self.history = history ?? ScanHistory() }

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
        confirmedReading = nil
        keyDraft = nil
        historySaveFailed = false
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
        confirmedReading = nil
        keyDraft = nil
        historySaveFailed = false
        raw = ""
        input = ""
        original = data
        photoRegion = region
        report = Report(status: .empty)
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
                input = scan.text
                stage = .keyChoice
            } catch {
                guard !Task.isCancelled else { return }
                report = Report(status: .empty)
                stage = .keyChoice
                scanNeedsReview = true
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

    func continueWithoutKey() {
        guard stage == .keyChoice else { return }
        evaluate(input, automatic: true)
    }

    func editBeforeKeyChoice(_ text: String) {
        input = text
        scanNeedsReview = false
    }

    func restore(_ saved: SavedScan, photo: Data) {
        reset()
        original = photo
        raw = saved.source
        input = saved.source
        savedID = saved.id
        if let method = saved.confirmedMethod {
            confirmedReading = Reading(id: method, text: saved.plaintext, reason: "Bestätigte Lesart")
            stage = .result
        } else {
            stage = .keyChoice
        }
    }

    func confirm(_ reading: Reading, using draft: KeyInputDraft) {
        job?.cancel()
        analysis?.cancel()
        confirmedReading = reading
        keyDraft = draft
        report = Report(status: .empty)
        problem = nil
        stage = .result
        saveConfirmed()
    }

    func saveConfirmed() {
        guard let original, let reading = confirmedReading else { return }
        do {
            savedID = try history.save(photo: original, plaintext: reading.text, method: reading.id.name,
                                       source: input, confirmed: reading.id, replacing: savedID)
            historySaveFailed = false
        } catch {
            historySaveFailed = true
        }
    }

    func evaluate(_ text: String, automatic: Bool = false) {
        job?.cancel()
        analysis?.cancel()
        if !automatic { scanNeedsReview = false }
        confirmedReading = nil
        keyDraft = nil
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
