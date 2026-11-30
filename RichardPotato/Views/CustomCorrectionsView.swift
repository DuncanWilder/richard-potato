import SwiftUI

struct CustomCorrectionsView: View {
    private enum Field: Hashable {
        case target(UUID)
        case newVariation(UUID)
        case existingVariation(UUID)
    }

    @EnvironmentObject private var controller: AppController
    @ViewState private var expanded: UUID?
    @ViewState private var target = ""
    @ViewState private var variation = ""
    @FocusState private var focus: Field?

    private var store: PreferencesStore { controller.store }

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(store.correctionGroups) { group in
                        VStack(alignment: .leading, spacing: 0) {
                            Button {
                                select(expanded == group.id ? nil : group.id)
                            } label: {
                                HStack {
                                    Image(
                                        systemName: expanded == group.id
                                            ? "chevron.down" : "chevron.right"
                                    )
                                    .font(.caption)
                                    Text(group.written.isEmpty ? "New correction" : group.written)
                                        .fontWeight(.medium)
                                    Spacer()
                                    Text(variationCount(group))
                                        .foregroundStyle(.secondary)
                                }
                                .padding(10)
                                .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            if expanded == group.id {
                                Divider()
                                editor(group)
                                    .padding(10)
                            }
                        }
                        .background(
                            .quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 8)
                        )
                        .id(group.id)
                    }

                    Button("Add correction", systemImage: "plus") {
                        select(nil)
                        let rule = TextCorrection(heard: "", written: "")
                        store.corrections.append(rule)
                        store.save()
                        select(rule.id)
                        focus = .target(rule.id)
                    }
                }
                .padding(24)
            }
            .onChange(of: store.corrections.count) { _, _ in
                if let focus, case .newVariation = focus { scroll.scrollTo(focus) }
            }
            .onChange(of: expanded) { _, id in
                if let id { scroll.scrollTo(id) }
            }
        }
        .onChange(of: focus) { previous, _ in
            if case .target(let id) = previous, expanded == id {
                commitTarget(id)
            }
        }
        .onAppear { select(store.correctionGroups.first?.id) }
        .onDisappear { select(nil) }
    }

    private func editor(_ group: CorrectionGroup) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Replace with").fontWeight(.medium)
            TextField("Type the intended phrase…", text: $target)
                .accessibilityLabel("Replace with")
                .focused($focus, equals: .target(group.id))
                .onSubmit {
                    if let id = commitTarget(group.id) {
                        focus = .newVariation(id)
                    }
                }

            Text("Misheard phrases").fontWeight(.medium)
                .padding(.top, 4)
            ForEach(group.rules.filter { !$0.heard.isEmpty || focus == .existingVariation($0.id) })
            { rule in
                HStack {
                    TextField("Misheard phrase", text: heardBinding(rule))
                        .focused($focus, equals: .existingVariation(rule.id))
                        .onSubmit { focus = .newVariation(group.id) }
                    Button("Remove variation", systemImage: "minus.circle") {
                        let id = store.removeVariation(rule.id, from: group)
                        expanded = id
                        focus = .newVariation(id)
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                }
            }

            if hasTarget {
                TextField("Type a misheard phrase…", text: $variation, axis: .vertical)
                    .accessibilityLabel("New misheard phrase")
                    .lineLimit(1...3)
                    .focused($focus, equals: .newVariation(group.id))
                    .id(Field.newVariation(group.id))
                    .onKeyPress(.return) {
                        addVariations(to: group.id)
                        return .handled
                    }
                    .onChange(of: variation) { _, value in
                        if value.contains(where: \.isNewline) { addVariations(to: group.id) }
                    }

                HStack {
                    Button("Add variation", systemImage: "plus") { addVariations(to: group.id) }
                    Spacer()
                    Text("Return adds a line · Paste one phrase per line")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else {
                Text("Enter the replacement phrase to add variations.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if store.hasConflictingVariation(in: group) {
                Text("A misheard phrase also belongs to another correction.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Divider()
            Button("Remove correction", role: .destructive) {
                let ids = Set(group.rules.map(\.id))
                expanded = nil
                store.corrections.removeAll { ids.contains($0.id) }
                store.save()
            }
        }
        .textFieldStyle(.roundedBorder)
    }

    private var hasTarget: Bool {
        !target.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func variationCount(_ group: CorrectionGroup) -> String {
        let count = group.rules.filter { !$0.heard.isEmpty }.count
        return count == 1 ? "1 variation" : "\(count) variations"
    }

    private func select(_ id: UUID?) {
        if let expanded {
            commitTarget(expanded)
            if let updated = self.expanded, !variation.isEmpty {
                addVariations(to: updated)
            }
        }
        let group = store.correctionGroups.first { group in group.rules.contains { $0.id == id } }
        focus = nil
        expanded = group?.id
        target = group?.written ?? ""
        variation = ""
    }

    @discardableResult
    private func commitTarget(_ id: UUID) -> UUID? {
        guard let group = store.correctionGroups.first(where: { $0.id == id }) else { return nil }
        guard group.written != target else { return id }
        guard hasTarget else {
            target = group.written
            return id
        }
        let updated = store.renameCorrection(group, to: target)
        expanded = updated
        return updated
    }

    private func addVariations(to id: UUID) {
        guard expanded == id, let updated = commitTarget(id),
            let group = store.correctionGroups.first(where: { $0.id == updated })
        else { return }
        guard !group.written.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            focus = .target(updated)
            return
        }
        let phrases = variation.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        variation = ""
        store.addVariations(phrases, to: group)
        focus = .newVariation(updated)
    }

    private func heardBinding(_ rule: TextCorrection) -> Binding<String> {
        Binding(
            get: { store.corrections.first { $0.id == rule.id }?.heard ?? "" },
            set: { value in
                guard let index = store.corrections.firstIndex(where: { $0.id == rule.id }) else {
                    return
                }
                store.corrections[index].heard = value
                store.save()
            }
        )
    }
}
