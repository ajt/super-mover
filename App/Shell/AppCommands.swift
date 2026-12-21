import SwiftUI

/// Menu bar commands and their keyboard shortcuts.
struct AppCommands: Commands {
  let model: AppModel
  let updater: AppUpdater
  let windowState: WindowState

  var body: some Commands {
    CommandGroup(after: .appInfo) {
      Button("Check for Updates…", action: updater.checkForUpdates)
    }

    CommandGroup(replacing: .newItem) {
      Button("New Rule", action: windowState.addRule)
        .keyboardShortcut("n")
        .disabled(windowState.selectedFolderID == nil)
      Button("Add Folder…", action: windowState.addFolder)
        .keyboardShortcut("o")
    }

    CommandMenu("Rules") {
      Button("Preview Rules", action: windowState.preview)
        .keyboardShortcut("p", modifiers: [.command, .shift])
        .disabled(windowState.selectedFolderID == nil)
      Button("Run Rules Now", action: model.scanAll)
        .keyboardShortcut("r")
        .disabled(model.configuration.isPaused)
      Divider()
      Button(model.configuration.isPaused ? "Resume Rules" : "Pause Rules", action: model.togglePaused)
        .keyboardShortcut(".", modifiers: [.command, .shift])
    }
  }
}
