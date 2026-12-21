import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
  let model = AppModel()
  let updater = AppUpdater()

  func applicationWillFinishLaunching(_ notification: Notification) {
    // Before the app finishes launching, so a hidden Dock icon does not flash up first.
    DockIcon.apply(isVisible: DockIcon.isVisiblePreference)
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    model.start()
    updater.start()
  }

  /// Rules keep running after the window is closed.
  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    false
  }

  /// Opening the app again always brings the main window back, even if another window
  /// such as Activity is still open. With both the Dock icon and the menu bar icon
  /// hidden, this is the only way to reach the app, and the main window leads to Settings.
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
    model.requestMainWindow()
    sender.activate()
    return false
  }
}
