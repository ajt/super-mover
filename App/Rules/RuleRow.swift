import SuperMoverCore
import SwiftUI

struct RuleRow: View {
  @Binding var rule: Rule

  var body: some View {
    HStack(alignment: .firstTextBaseline) {
      Toggle("Enabled", isOn: $rule.isEnabled)
        .labelsHidden()
      VStack(alignment: .leading, spacing: Metrics.tightSpacing / 2) {
        Text(rule.name)
        Text(rule.isComplete ? rule.summary : "Incomplete: this rule will not run until every field is filled in.")
          .font(.callout)
          .foregroundStyle(rule.isComplete ? AnyShapeStyle(.secondary) : AnyShapeStyle(.orange))
          .lineLimit(2)
      }
    }
    .padding(.vertical, Metrics.tightSpacing / 2)
    .accessibilityElement(children: .combine)
  }
}
