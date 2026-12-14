import NaviDictation
import SwiftUI

enum VocabularyMetrics {
    static let removeIconSize: CGFloat = 13
}

struct VocabularyPage: View {
    let store: VocabularyStore
    @State private var draft = ""
    @FocusState private var isTyping: Bool

    var body: some View {
        Form {
            Section {
                HStack(spacing: 8) {
                    TextField("New Word", text: $draft, prompt: Text("Add a name or word"))
                        .labelsHidden()
                        .focused($isTyping)
                        .onSubmit(add)
                    Button("Add", action: add).disabled(!canAdd)
                }
            } footer: {
                Text(summary)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Section { words } header: { SectionTitle("Words") }
        }
        .formStyle(.grouped)
    }

    @ViewBuilder private var words: some View {
        let terms = store.added + store.learned
        if terms.isEmpty {
            Text("Words you add or copy often show up here")
                .foregroundStyle(.secondary)
        } else {
            ForEach(terms) { term in
                WordRow(term: term) { store.remove(term.id) }
            }
        }
    }

    private var canAdd: Bool {
        draft.trimmingCharacters(in: .whitespaces).count >= Vocabulary.minTermLength
    }

    private var summary: String {
        let added = store.added.count
        let learned = store.learned.count
        return "\(added) added, \(learned) learned. Parakeet uses \(store.boostedCount) of \(Vocabulary.engineLimit)."
    }

    private func add() {
        guard store.add(draft) else { return }
        draft = ""
        isTyping = true
    }
}

private struct WordRow: View {
    let term: VocabularyTerm
    let remove: () -> Void

    var body: some View {
        LabeledContent {
            Button(action: remove) {
                Image(systemName: "minus.circle")
                    .font(.system(size: VocabularyMetrics.removeIconSize))
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
            .help(term.source == .learned ? "Remove; Navi will not learn it again" : "Remove")
            .accessibilityLabel("Remove \(term.text)")
        } label: {
            Text(term.text).lineLimit(1).truncationMode(.tail)
            if term.source == .learned { Text("Learned") }
        }
    }
}
