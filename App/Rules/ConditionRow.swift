import SuperMoverCore
import SwiftUI

struct ConditionRow: View {
  @Binding var condition: Condition
  let didRemove: () -> Void

  var body: some View {
    HStack(spacing: Metrics.spacing) {
      Picker("Attribute", selection: $condition.attribute) {
        ForEach(ConditionAttribute.allCases, id: \.self) { attribute in
          Text(attribute.title).tag(attribute)
        }
      }
      .frame(width: Metrics.conditionPickerWidth)

      switch condition.attribute.valueType {
      case .text:
        Picker("Comparison", selection: $condition.textOperator) {
          ForEach(TextOperator.allCases, id: \.self) { textOperator in
            Text(textOperator.title).tag(textOperator)
          }
        }
        .frame(width: Metrics.conditionPickerWidth)
        TextField("Value", text: $condition.text)
          .textFieldStyle(.roundedBorder)
      case .kind:
        Picker("Comparison", selection: $condition.isNegated) {
          Text("is").tag(false)
          Text("is not").tag(true)
        }
        .frame(width: Metrics.conditionPickerWidth)
        Picker("Kind", selection: $condition.kind) {
          ForEach(FileKind.allCases, id: \.self) { kind in
            Text(kind.title).tag(kind)
          }
        }
        .fixedSize()
        Spacer()
      case .size:
        Picker("Comparison", selection: $condition.comparison) {
          Text("is larger than").tag(Comparison.greaterThan)
          Text("is smaller than").tag(Comparison.lessThan)
        }
        .frame(width: Metrics.conditionPickerWidth)
        AmountField(amount: $condition.amount)
        Picker("Unit", selection: $condition.sizeUnit) {
          ForEach(SizeUnit.allCases, id: \.self) { unit in
            Text(unit.title).tag(unit)
          }
        }
        .fixedSize()
        Spacer()
      case .date:
        Picker("Comparison", selection: $condition.comparison) {
          Text("is older than").tag(Comparison.greaterThan)
          Text("is within the last").tag(Comparison.lessThan)
        }
        .frame(width: Metrics.conditionPickerWidth)
        AmountField(amount: $condition.amount)
        Picker("Unit", selection: $condition.timeUnit) {
          ForEach(TimeUnit.allCases, id: \.self) { unit in
            Text(unit.title).tag(unit)
          }
        }
        .fixedSize()
        Spacer()
      case .none:
        Spacer()
      }

      Button("Remove Condition", systemImage: "minus.circle", action: didRemove)
        .buttonStyle(.borderless)
        .labelStyle(.iconOnly)
    }
    .labelsHidden()
  }
}
