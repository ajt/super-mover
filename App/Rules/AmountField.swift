import SwiftUI

/// A short numeric field for sizes and ages.
struct AmountField: View {
  @Binding var amount: Double

  var body: some View {
    TextField("Amount", value: $amount, format: .number)
      .textFieldStyle(.roundedBorder)
      .multilineTextAlignment(.trailing)
      .frame(width: Metrics.amountFieldWidth)
  }
}
