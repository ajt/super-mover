import SuperMoverCore
import SwiftUI

/// The "Do this to the matched file" half of the rule editor.
struct ActionsEditor: View {
  @Binding var rule: Rule

  var body: some View {
    VStack(alignment: .leading, spacing: Metrics.spacing) {
      Text("Do this to the matched file or folder, in order:")

      ForEach($rule.actions) { $action in
        ActionRow(action: $action) {
          remove(action)
        }
      }

      Button("Add Action", systemImage: "plus", action: add)
        .buttonStyle(.borderless)
    }
    .animation(.default, value: rule.actions.map(\.id))
  }

  private func add() {
    rule.actions.append(Action())
  }

  private func remove(_ action: Action) {
    rule.actions.removeAll { $0.id == action.id }
  }
}
