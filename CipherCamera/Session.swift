import PhotosUI
import SwiftUI

@MainActor final class Session: ObservableObject {
    enum Stage { case capture, reading, result }
    @Published var stage = Stage.capture
    @Published var problem: String?
    @Published var original: Data?
    @Published var raw = ""
    @Published var input = ""
    @Published var report = Report(status: .empty)
    @Published var scanNeedsReview = false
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
        scanNeedsReview = false
        savedID = nil
        raw = ""
        input = ""
        report = Report(status: .empty)
        stage = .capture
    }

    func photo(_ data: Data?) {
        guard let data else {
            problem = "Das Foto konnte nicht geladen werden. Wähle ein anderes Bild oder gib den Text ein."
            return
        }
        camera.stop()
        scanNeedsReview = false
        savedID = nil
        original = data
        stage = .reading
        job = Task {
            do {
                let scan = try await Task.detached(priority: .userInitiated) { try Recognition.scan(data) }.value
                guard !Task.isCancelled else { return }
                raw = scan.text
                scanNeedsReview = scan.needsReview
                evaluate(scan.text)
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

    func evaluate(_ text: String) {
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
