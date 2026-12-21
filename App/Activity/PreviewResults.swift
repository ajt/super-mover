import SuperMoverCore
import SwiftUI

/// The body of a preview: loading, an error, nothing to do, or the planned changes.
struct PreviewResults: View {
  let result: ScanResult?
  let folderName: String

  var body: some View {
    if let result {
      if let errorMessage = result.errorMessage {
        ContentUnavailableView(
          "Folder Could Not Be Read", systemImage: "exclamationmark.triangle", description: Text(errorMessage))
      } else if result.runs.isEmpty {
        ContentUnavailableView(
          "Nothing to Do", systemImage: "checkmark.circle",
          description: Text("No file in “\(folderName)” would be changed right now."))
      } else {
        List(result.runs) { run in
          RunRow(
            fileName: run.originalURL.lastPathComponent, ruleName: run.ruleName, steps: run.steps,
            errorMessage: run.errorMessage, date: nil)
        }
      }
    } else {
      ProgressView()
    }
  }
}
