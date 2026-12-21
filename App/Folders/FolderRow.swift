import SuperMoverCore
import SwiftUI

struct FolderRow: View {
  @Environment(AppModel.self) private var model
  @Environment(WindowState.self) private var windowState
  let folder: WatchedFolder
  let errorMessage: String?

  var body: some View {
    Label {
      Text(folder.displayName)
        .foregroundStyle(folder.isEnabled ? .primary : .secondary)
    } icon: {
      Image(systemName: iconName)
        .foregroundStyle(errorMessage == nil ? AnyShapeStyle(.tint) : AnyShapeStyle(.orange))
    }
    .help(errorMessage ?? folder.path)
    .accessibilityValue(statusDescription)
    .contextMenu {
      Button(folder.isEnabled ? "Stop Watching" : "Start Watching", action: toggleWatching)
      Button("Show in Finder", action: showInFinder)
      Divider()
      Button("Remove…", role: .destructive, action: requestRemoval)
    }
  }

  private var iconName: String {
    if errorMessage != nil {
      "exclamationmark.triangle"
    } else if folder.isEnabled {
      "folder"
    } else {
      "folder.badge.minus"
    }
  }

  private var statusDescription: String {
    if errorMessage != nil {
      "Could not be read"
    } else if folder.isEnabled {
      "Watching"
    } else {
      "Not watching"
    }
  }

  private func toggleWatching() {
    model.updateFolder(folder.id) { $0.isEnabled.toggle() }
  }

  private func showInFinder() {
    NSWorkspace.shared.activateFileViewerSelecting([folder.url])
  }

  private func requestRemoval() {
    windowState.folderPendingRemoval = folder
  }
}
