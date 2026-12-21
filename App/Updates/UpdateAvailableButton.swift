import SwiftUI

/// Offers an update that a background check found. Shows nothing when there is none.
struct UpdateAvailableButton: View {
  @Environment(AppUpdater.self) private var updater

  var body: some View {
    if let version = updater.availableVersion {
      Button("Update to \(version)", systemImage: "arrow.down.circle.fill", action: updater.checkForUpdates)
        .foregroundStyle(.tint)
        .help("A new version of Super Mover is ready to install")
    }
  }
}
