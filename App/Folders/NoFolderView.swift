import SwiftUI

/// Shown when no folder is selected; doubles as the first-run welcome.
struct NoFolderView: View {
  @Environment(AppModel.self) private var model
  @Environment(WindowState.self) private var windowState

  var body: some View {
    if model.configuration.folders.isEmpty {
      ContentUnavailableView {
        Label("Watch a Folder", systemImage: "folder.badge.gearshape")
      } description: {
        Text("Pick a folder such as Downloads, then give it rules that file, rename, or tag whatever lands there. You can also drag a folder into the sidebar.")
      } actions: {
        Button("Add Folder…", action: windowState.addFolder)
          .buttonStyle(.borderedProminent)
        Text("or press ⌘O")
          .font(.callout)
          .foregroundStyle(.secondary)
      }
    } else {
      ContentUnavailableView(
        "No Folder Selected", systemImage: "folder", description: Text("Select a folder to see its rules."))
    }
  }
}
