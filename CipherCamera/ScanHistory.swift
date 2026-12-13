import Foundation
import SwiftUI

struct SavedScan: Codable, Identifiable {
    let id: UUID
    let date: Date
    let plaintext: String
    let method: String
    let source: String
    var confirmedMethod: CipherMethod? = nil
}

@MainActor final class ScanHistory: ObservableObject {
    @Published private(set) var scans: [SavedScan] = []
    @Published private(set) var unavailable = false
    private let root: URL

    init(root: URL? = nil) {
        self.root = root ?? URL.applicationSupportDirectory.appending(path: "CipherHistory", directoryHint: .isDirectory)
        reload()
    }

    func reload() {
        do {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            var directory = root
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try directory.setResourceValues(values)
            let entries = try FileManager.default.contentsOfDirectory(
                at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]
            )
            scans = entries.compactMap { folder in
                guard UUID(uuidString: folder.lastPathComponent) != nil,
                    let bytes = try? Data(contentsOf: folder.appending(path: "scan.json"))
                else { return nil }
                return try? JSONDecoder().decode(SavedScan.self, from: bytes)
            }.sorted { $0.date > $1.date }
            unavailable = false
        } catch {
            unavailable = true
        }
    }

    func save(photo: Data, plaintext: String, method: String, source: String,
              confirmed: CipherMethod? = nil, replacing id: UUID? = nil) throws -> UUID {
        guard !unavailable else { throw CocoaError(.fileWriteUnknown) }
        let protection: Data.WritingOptions = [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
        if let index = scans.firstIndex(where: { $0.id == id }) {
            let previous = scans[index]
            let revised = SavedScan(id: previous.id, date: previous.date, plaintext: plaintext, method: method,
                                    source: source, confirmedMethod: confirmed)
            try JSONEncoder().encode(revised).write(to: folder(for: previous).appending(path: "scan.json"), options: protection)
            scans[index] = revised
            return previous.id
        }
        let entry = SavedScan(id: UUID(), date: .now, plaintext: plaintext, method: method, source: source,
                              confirmedMethod: confirmed)
        let temporary = root.appending(path: "." + entry.id.uuidString, directoryHint: .isDirectory)
        let destination = folder(for: entry)
        try FileManager.default.createDirectory(at: temporary, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: temporary) }
        try photo.write(to: temporary.appending(path: "original.image"), options: protection)
        try JSONEncoder().encode(entry).write(to: temporary.appending(path: "scan.json"), options: protection)
        try FileManager.default.moveItem(at: temporary, to: destination)
        scans.insert(entry, at: 0)
        return entry.id
    }

    func photo(for scan: SavedScan) -> URL { folder(for: scan).appending(path: "original.image") }

    func delete(_ scan: SavedScan) throws {
        try FileManager.default.removeItem(at: folder(for: scan))
        scans.removeAll { $0.id == scan.id }
    }

    private func folder(for scan: SavedScan) -> URL {
        root.appending(path: scan.id.uuidString, directoryHint: .isDirectory)
    }
}
