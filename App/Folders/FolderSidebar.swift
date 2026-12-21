import SuperMoverCore
import SwiftUI

/// Lists the watched folders. Folders can be dragged in from Finder.
struct FolderSidebar: View {
  @Environment(AppModel.self) private var model
  @Environment(WindowState.self) private var windowState

  var body: some View {
    @Bindable var windowState = windowState
    List(selection: $windowState.selectedFolderID) {
      Section("Watched Folders") {
        ForEach(model.configuration.folders) { folder in
          FolderRow(folder: folder, errorMessage: model.folderErrors[folder.id])
            .tag(folder.id)
        }
      }
    }
    .dropDestination(for: URL.self, action: didDrop)
    .animation(.default, value: model.configuration.folders.map(\.id))
    .safeAreaInset(edge: .bottom, alignment: .leading) {
      VStack(alignment: .leading, spacing: Metrics.spacing) {
        UpdateAvailableButton()
        HStack {
          Button("Add Folder", systemImage: "plus", action: windowState.addFolder)
            .help("Add a folder to watch (⌘O)")
          Spacer()
          // Always reachable from the window: with the Dock and menu bar icons both
          // hidden, there is no menu to open Settings from.
          SettingsLink {
            Label("Settings", systemImage: "gearshape")
          }
          .labelStyle(.iconOnly)
          .help("Settings (⌘,)")
        }
      }
      .buttonStyle(.borderless)
      .padding(Metrics.spacing)
    }
    .confirmationDialog(
      "Stop watching this folder and delete its rules?", item: $windowState.folderPendingRemoval
    ) { folder in
      Button("Remove “\(folder.displayName)”", role: .destructive) {
        model.removeFolder(folder.id)
      }
    } message: { folder in
      Text("The folder and its files are not touched. Its ^[\(folder.rules.count) rule](inflect: true) cannot be recovered.")
    }
  }

  private func didDrop(_ urls: [URL], _: CGPoint) -> Bool {
    let folders = urls.filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
    for url in folders {
      windowState.selectedFolderID = model.addFolder(at: url)
    }
    return !folders.isEmpty
  }
}
