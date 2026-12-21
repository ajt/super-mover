import SwiftUI

@main
struct SuperMoverApp: App {
  @NSApplicationDelegateAdaptor private var delegate: AppDelegate
  @State private var windowState = WindowState()
  @AppStorage(PreferenceKey.showsMenuBarIcon) private var showsMenuBarIcon = true
  @Environment(\.openWindow) private var openWindow

  var body: some Scene {
    Window("Super Mover", id: WindowID.main) {
      ContentView()
        .environment(delegate.model)
        .environment(delegate.updater)
        .environment(windowState)
    }
    .defaultSize(Metrics.mainWindowSize)
    .commands {
      AppCommands(model: delegate.model, updater: delegate.updater, windowState: windowState)
    }
    .onChange(of: delegate.model.mainWindowRequestCount, showMainWindow)

    Window("Activity", id: WindowID.activity) {
      ActivityView()
        .environment(delegate.model)
    }
    .defaultSize(Metrics.activityWindowSize)
    .keyboardShortcut("0", modifiers: [.command, .shift])

    Settings {
      SettingsView()
        .environment(delegate.model)
        .environment(delegate.updater)
    }

    MenuBarExtra(isInserted: $showsMenuBarIcon) {
      StatusMenu()
        .environment(delegate.model)
        .environment(delegate.updater)
    } label: {
      MenuBarLabel(isPaused: delegate.model.configuration.isPaused)
    }
  }

  private func showMainWindow() {
    openWindow(id: WindowID.main)
  }
}
