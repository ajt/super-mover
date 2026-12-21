import SwiftUI

/// The menu shown from the menu bar icon.
struct StatusMenu: View {
  @Environment(AppModel.self) private var model
  @Environment(AppUpdater.self) private var updater
  @Environment(\.openWindow) private var openWindow
  @Environment(\.openSettings) private var openSettings

  var body: some View {
    Button(model.configuration.isPaused ? "Resume Rules" : "Pause Rules", action: model.togglePaused)
    Button("Run Rules Now", action: model.scanAll)
      .disabled(model.configuration.isPaused)
    Divider()
    Button("Open Super Mover", action: openMainWindow)
    Button("Activity", action: openActivityWindow)
    Button("Settings…", action: showSettings)
    Button(updateTitle, action: updater.checkForUpdates)
    Divider()
    Button("Quit Super Mover", action: quit)
  }

  private var updateTitle: String {
    if let version = updater.availableVersion {
      "Update to \(version)…"
    } else {
      "Check for Updates…"
    }
  }

  private func openMainWindow() {
    openWindow(id: WindowID.main)
    NSApplication.shared.activate()
  }

  private func openActivityWindow() {
    openWindow(id: WindowID.activity)
    NSApplication.shared.activate()
  }

  private func showSettings() {
    openSettings()
    // Without a Dock icon the app is in the background, and the window would open behind others.
    NSApplication.shared.activate()
  }

  private func quit() {
    NSApplication.shared.terminate(nil)
  }
}
