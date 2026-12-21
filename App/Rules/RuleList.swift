import SuperMoverCore
import SwiftUI

/// The ordered, searchable list of a folder's rules.
struct RuleList: View {
  @Environment(WindowState.self) private var windowState
  @Binding var folder: WatchedFolder

  var body: some View {
    @Bindable var windowState = windowState
    let rules = visibleRules
    List(selection: $windowState.selectedRuleID) {
      Section {
        ForEach(rules, id: \.wrappedValue.id) { rule in
          RuleRow(rule: rule)
            .tag(rule.wrappedValue.id)
            // Order is only meaningful, and only editable, when every rule is showing.
            .moveDisabled(isSearching)
        }
        .onMove(perform: move)
      } footer: {
        Text("For each file, only the first matching rule runs. Drag to reorder.")
      }
    }
    .overlay {
      if rules.isEmpty {
        ContentUnavailableView.search
      }
    }
    .contextMenu(forSelectionType: UUID.self) { ids in
      if let rule = rule(in: ids) {
        Button("Edit…") { windowState.editedRule = rule }
        Button("Duplicate") { duplicate(rule) }
        Divider()
        Button("Delete…", role: .destructive) { windowState.rulePendingDeletion = rule }
      }
    } primaryAction: { ids in
      edit(ids)
    }
    .onDeleteCommand(perform: requestDeletionOfSelection)
    .animation(.default, value: folder.rules.map(\.id))
  }

  private var query: String {
    windowState.searchText.trimmingCharacters(in: .whitespaces)
  }

  private var isSearching: Bool {
    !query.isEmpty
  }

  private var visibleRules: [Binding<Rule>] {
    guard isSearching else { return Array($folder.rules) }
    return $folder.rules.filter { rule in
      rule.wrappedValue.name.localizedStandardContains(query)
        || rule.wrappedValue.summary.localizedStandardContains(query)
    }
  }

  private func rule(in ids: Set<UUID>) -> Rule? {
    folder.rules.first { ids.contains($0.id) }
  }

  private func edit(_ ids: Set<UUID>) {
    windowState.editedRule = rule(in: ids)
  }

  private func move(from source: IndexSet, to destination: Int) {
    folder.rules.move(fromOffsets: source, toOffset: destination)
  }

  private func duplicate(_ rule: Rule) {
    let copy = rule.duplicated()
    let index = folder.rules.firstIndex { $0.id == rule.id } ?? folder.rules.endIndex - 1
    folder.rules.insert(copy, at: index + 1)
    windowState.selectedRuleID = copy.id
  }

  private func requestDeletionOfSelection() {
    windowState.rulePendingDeletion = folder.rules.first { $0.id == windowState.selectedRuleID }
  }
}
