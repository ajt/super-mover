import SuperMoverCore
import SwiftUI

/// Explains, above the rule list, why rules might not be running.
struct StatusBanners: View {
  @Environment(AppModel.self) private var model
  let folder: WatchedFolder

  var body: some View {
    VStack(spacing: 0) {
      if let loadError = model.loadError {
        Banner(text: loadError, systemImage: "exclamationmark.triangle")
      }
      if let errorMessage = model.folderErrors[folder.id] {
        Banner(text: "This folder could not be read. \(errorMessage)", systemImage: "exclamationmark.triangle")
      }
      if model.configuration.isPaused {
        Banner(text: "Rules are paused. Choose Rules > Resume Rules to start them again.", systemImage: "pause.circle")
      } else if !folder.isEnabled {
        Banner(text: "This folder is not being watched.", systemImage: "folder.badge.minus")
      }
    }
    .animation(.default, value: model.configuration.isPaused)
    .animation(.default, value: folder.isEnabled)
  }
}
