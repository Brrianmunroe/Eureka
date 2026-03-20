//
//  DraftTranscriptStore.swift
//  Eureka
//

import Foundation

/// Persists the in-progress capture transcript (email-draft style) so relaunch or crashes lose less work.
enum DraftTranscriptStore {
    private static let fileName = "recording-draft.json"

    private static var fileURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(fileName)
    }

    private struct Payload: Codable {
        var text: String
        var updatedAt: Date
    }

    /// Writes the draft. Empty/whitespace-only text removes the file.
    static func save(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            clear()
            return
        }
        do {
            let payload = Payload(text: text, updatedAt: .now)
            let data = try JSONEncoder().encode(payload)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            // Intentionally silent: no new user-facing copy for V1.
        }
    }

    static func load() -> String? {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return nil }
        do {
            let data = try Data(contentsOf: fileURL)
            let payload = try JSONDecoder().decode(Payload.self, from: data)
            return payload.text
        } catch {
            return nil
        }
    }

    static func clear() {
        try? FileManager.default.removeItem(at: fileURL)
    }
}
