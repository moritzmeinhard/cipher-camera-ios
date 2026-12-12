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
    @Published var demo = false
    private var job: Task<Void, Never>?
    private var analysis: Task<Report, Never>?
    let example = Bundle.main.url(forResource: "Example", withExtension: "jpg").flatMap {
        try? Data(contentsOf: $0)
    }
    let camera = Camera()

    func reset() {
        job?.cancel()
        analysis?.cancel()
        camera.stop()
        problem = nil
        original = nil
        demo = false
        raw = ""
        input = ""
        report = Report(status: .empty)
        stage = .capture
    }

    func photo(_ data: Data?, example: Bool = false) {
        guard let data else {
            problem = "Das Foto konnte nicht geladen werden. Wähle ein anderes Bild oder gib den Text ein."
            return
        }
        camera.stop()
        demo = example
        original = data
        stage = .reading
        job = Task {
            do {
                let text = try await Task.detached(priority: .userInitiated) { try Recognition.read(data) }.value
                guard !Task.isCancelled else { return }
                raw = text
                evaluate(text)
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
