import Foundation
#if canImport(Darwin)
import Darwin
#endif

enum VoiceTake: String, CaseIterable, Identifiable {
    case draft, first, latest

    var id: String { rawValue }
    var title: String {
        switch self {
        case .draft: return "New attempt"
        case .first: return "First saved"
        case .latest: return "Latest saved"
        }
    }
}

/// Only the app target can access this folder. File names use the Warsh thumn ID,
/// never a device identifier or user name. A draft cannot overwrite a saved take.
struct VoiceFiles {
    static let local = VoiceFiles(directory: FileManager.default
        .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("VoicePractice", isDirectory: true))

    let directory: URL
    private let manager = FileManager.default

    func url(for take: VoiceTake, in passage: Passage) -> URL {
        directory.appendingPathComponent("\(passage.id)-\(take.rawValue).m4a")
    }

    func takes(in passage: Passage) -> [VoiceTake] {
        VoiceTake.allCases.filter { manager.fileExists(atPath: url(for: $0, in: passage).path) }
    }

    func passages() throws -> [Passage] {
        guard manager.fileExists(atPath: directory.path) else { return [] }
        let names = Set(try manager.contentsOfDirectory(atPath: directory.path))
        return Passage.all.filter { passage in
            VoiceTake.allCases.contains { names.contains(url(for: $0, in: passage).lastPathComponent) }
        }
    }

    func newDraft(in passage: Passage) throws -> URL {
        let draft = url(for: .draft, in: passage)
        guard !manager.fileExists(atPath: draft.path) else { throw CocoaError(.fileWriteFileExists) }
        try manager.createDirectory(at: directory, withIntermediateDirectories: true)
        #if os(iOS)
        var folder = directory
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
        try manager.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: folder.path)
        #endif
        return draft
    }

    func saveDraft(in passage: Passage) throws {
        let draft = url(for: .draft, in: passage)
        let existing = takes(in: passage)
        let destination = url(for: existing.contains(.first) ? .latest : .first, in: passage)
        guard (try draft.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0) > 0 else {
            throw CocoaError(.fileReadCorruptFile)
        }
        // Both paths are in the same directory. Rename replaces the previous
        // latest atomically, so a failed save leaves the comparison intact.
        guard rename(draft.path, destination.path) == 0 else { throw CocoaError(.fileWriteUnknown) }
    }

    func delete(_ take: VoiceTake, in passage: Passage) throws {
        try manager.removeItem(at: url(for: take, in: passage))
        // Keep the oldest surviving take as the baseline for future comparisons.
        if take == .first, takes(in: passage).contains(.latest) {
            try manager.moveItem(at: url(for: .latest, in: passage), to: url(for: .first, in: passage))
        }
    }
}
