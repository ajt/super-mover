import SwiftUI

/// Everything the rules have done since the app was opened, newest first.
struct ActivityView: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    VStack(spacing: 0) {
      if model.activity.isEmpty {
        ContentUnavailableView(
          "No Activity Yet", systemImage: "clock",
          description: Text("Everything the rules do while Super Mover is open is listed here."))
      } else {
        List(model.activity) { entry in
          RunRow(
            fileName: entry.fileName, ruleName: "\(entry.ruleName) in \(entry.folderName)", steps: entry.steps,
            errorMessage: entry.errorMessage, date: entry.date)
        }
      }
    }
    .animation(.default, value: model.activity.map(\.id))
    .toolbar {
      Button("Clear", systemImage: "trash", action: model.clearActivity)
        .help("Clear the activity list")
        .disabled(model.activity.isEmpty)
    }
  }
}
