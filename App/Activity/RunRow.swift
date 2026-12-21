import SwiftUI

/// One file and what a rule did, or would do, to it.
struct RunRow: View {
  let fileName: String
  let ruleName: String
  let steps: [String]
  let errorMessage: String?
  let date: Date?

  var body: some View {
    VStack(alignment: .leading, spacing: Metrics.tightSpacing) {
      HStack(alignment: .firstTextBaseline) {
        Text(fileName)
          .font(.headline)
          .lineLimit(1)
          .truncationMode(.middle)
        Spacer()
        if let date {
          Text(date, format: .dateTime.month().day().hour().minute().second())
            .font(.callout)
            .foregroundStyle(.secondary)
        }
      }
      Text(ruleName)
        .font(.callout)
        .foregroundStyle(.secondary)
      // Steps can repeat ("Run shell script" twice), so they are identified by position;
      // the list is fixed once the row exists.
      ForEach(Array(steps.enumerated()), id: \.offset) { _, step in
        Label(step, systemImage: "arrow.turn.down.right")
          .font(.callout)
      }
      if let errorMessage {
        Label(errorMessage, systemImage: "xmark.octagon")
          .font(.callout)
          .foregroundStyle(.red)
      }
    }
    .padding(.vertical, Metrics.tightSpacing)
    .accessibilityElement(children: .combine)
  }
}
