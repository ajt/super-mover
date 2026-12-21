import SwiftUI

struct Banner: View {
  let text: String
  let systemImage: String

  var body: some View {
    Label(text, systemImage: systemImage)
      .font(.callout)
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.horizontal, Metrics.sectionSpacing)
      .padding(.vertical, Metrics.spacing)
      .background(.orange.quaternary)
      .transition(.opacity)
  }
}
