import Foundation
import Testing

@testable import RichardPotato

@Suite("Correction groups")
struct CorrectionGroupTests {
    @Test("Grouping saved rows preserves matching order and edits all variations")
    @MainActor func editSavedGroup() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
            UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("settings.json")
        let first = TextCorrection(heard: "pool request", written: "pull request")
        let conflict = TextCorrection(heard: "POOL REQUEST", written: "other")
        let last = TextCorrection(heard: "Paul request", written: "pull request")
        var settings = StoredSettings()
        settings.corrections = [first, conflict, last]
        try SettingsFile(url: url).save(settings)

        let store = PreferencesStore(fileURL: url, legacyDomains: [])
        let group = try #require(store.correctionGroups.first)
        #expect(group.rules == [first, last])
        #expect(store.corrections == settings.corrections)
        #expect(
            store.correct("Pool request, then Paul request.") == "pull request, then pull request.")
        #expect(store.hasConflictingVariation(in: group))

        let id = store.renameCorrection(group, to: "PR")
        let renamed = try #require(store.correctionGroups.first { $0.id == id })
        store.addVariations(["pool requests", "pull requests"], to: renamed)
        let updated = try #require(store.correctionGroups.first { $0.id == id })
        store.removeVariation(last.id, from: updated)

        let restored = PreferencesStore(fileURL: url, legacyDomains: [])
        #expect(Array(restored.corrections.prefix(2).map(\.id)) == [first.id, conflict.id])
        #expect(
            restored.correct("Paul request, pool request, pool requests.")
                == "Paul request, PR, PR.")
    }
}
