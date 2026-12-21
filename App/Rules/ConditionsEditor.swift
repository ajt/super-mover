import SuperMoverCore
import SwiftUI

/// The "If … of these conditions are met" half of the rule editor.
struct ConditionsEditor: View {
  @Binding var rule: Rule

  var body: some View {
    VStack(alignment: .leading, spacing: Metrics.spacing) {
      HStack(spacing: Metrics.spacing) {
        Text("If")
        Picker("Conditions to match", selection: $rule.matchMode) {
          ForEach(MatchMode.allCases, id: \.self) { mode in
            Text(mode.title).tag(mode)
          }
        }
        .labelsHidden()
        .fixedSize()
        Text("of these conditions are met:")
      }

      ForEach($rule.conditions) { $condition in
        ConditionRow(condition: $condition) {
          remove(condition)
        }
      }

      Button("Add Condition", systemImage: "plus", action: add)
        .buttonStyle(.borderless)
    }
    .animation(.default, value: rule.conditions.map(\.id))
  }

  private func add() {
    rule.conditions.append(Condition())
  }

  private func remove(_ condition: Condition) {
    rule.conditions.removeAll { $0.id == condition.id }
  }
}
