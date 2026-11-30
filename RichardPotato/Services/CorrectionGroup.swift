import Foundation

struct CorrectionGroup: Identifiable {
    let id: UUID
    let written: String
    var rules: [TextCorrection]
}

extension PreferencesStore {
    var correctionGroups: [CorrectionGroup] {
        var groups: [CorrectionGroup] = []
        var indices: [String: Int] = [:]
        for rule in corrections {
            if !rule.written.isEmpty, let index = indices[rule.written] {
                groups[index].rules.append(rule)
            } else {
                if !rule.written.isEmpty { indices[rule.written] = groups.count }
                groups.append(CorrectionGroup(id: rule.id, written: rule.written, rules: [rule]))
            }
        }
        return groups
    }

    func renameCorrection(_ group: CorrectionGroup, to written: String) -> UUID {
        let ids = Set(group.rules.map(\.id))
        corrections = corrections.map { rule in
            guard ids.contains(rule.id) else { return rule }
            var updated = rule
            updated.written = written
            return updated
        }
        save()
        return correctionGroups.first { $0.rules.contains { $0.id == group.id } }?.id ?? group.id
    }

    func addVariations(_ phrases: [String], to group: CorrectionGroup) {
        guard let first = phrases.first else { return }
        var added = phrases[...]
        if let placeholder = group.rules.first(where: { $0.heard.isEmpty }),
            let index = corrections.firstIndex(where: { $0.id == placeholder.id })
        {
            corrections[index].heard = first
            added = added.dropFirst()
        }
        corrections.append(
            contentsOf: added.map { TextCorrection(heard: $0, written: group.written) })
        save()
    }

    @discardableResult
    func removeVariation(_ id: UUID, from group: CorrectionGroup) -> UUID {
        if group.rules.count == 1, let index = corrections.firstIndex(where: { $0.id == id }) {
            corrections[index].heard = ""
        } else {
            corrections.removeAll { $0.id == id }
        }
        save()
        return group.rules.first { $0.id != id }?.id ?? group.id
    }

    func hasConflictingVariation(in group: CorrectionGroup) -> Bool {
        group.rules.contains { rule in
            let phrase = rule.heard.trimmingCharacters(in: .whitespacesAndNewlines)
            return !phrase.isEmpty
                && corrections.contains {
                    $0.written != group.written
                        && !$0.written.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        && $0.heard.trimmingCharacters(in: .whitespacesAndNewlines)
                            .compare(phrase, options: [.caseInsensitive]) == .orderedSame
                }
        }
    }
}
