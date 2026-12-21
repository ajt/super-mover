import SuperMoverCore
import SwiftUI

/// Shows what the given folder's enabled rules would do right now. Nothing is changed.
struct PreviewSheet: View {
  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  let title: String
  let folder: WatchedFolder

  @State private var result: ScanResult?

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      VStack(alignment: .leading, spacing: Metrics.tightSpacing) {
        Text(title)
          .font(.headline)
        Text("Nothing has been changed. Files a rule has already handled are not listed again.")
          .font(.callout)
          .foregroundStyle(.secondary)
      }
      .padding(Metrics.sectionSpacing)
      Divider()

      PreviewResults(result: result, folderName: folder.displayName)
        .frame(maxWidth: .infinity, maxHeight: .infinity)

      Divider()
      HStack {
        if let count = result?.runs.count, count > 0 {
          Text("^[\(count) file](inflect: true) would be changed")
            .foregroundStyle(.secondary)
        }
        Spacer()
        Button("Done", action: close)
          .keyboardShortcut(.defaultAction)
      }
      .padding(Metrics.sectionSpacing)
    }
    .frame(
      minWidth: Metrics.previewMinSize.width, idealWidth: Metrics.previewMinSize.width,
      minHeight: Metrics.previewMinSize.height, idealHeight: Metrics.previewMinSize.height
    )
    .task(loadPreview)
  }

  private func loadPreview() async {
    result = await model.preview(folder)
  }

  private func close() {
    dismiss()
  }
}
