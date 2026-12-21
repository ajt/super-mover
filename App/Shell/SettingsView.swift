import SwiftUI

struct SettingsView: View {
  @Environment(AppModel.self) private var model
  @Environment(AppUpdater.self) private var updater
  @AppStorage(PreferenceKey.showsDockIcon) private var showsDockIcon = true
  @AppStorage(PreferenceKey.showsMenuBarIcon) private var showsMenuBarIcon = true
  @State private var isLaunchedAtLogin = false
  @State private var checksForUpdates = false

  var body: some View {
    @Bindable var model = model
    Form {
      Section {
        Toggle("Open Super Mover at login", isOn: $isLaunchedAtLogin)
          .onChange(of: isLaunchedAtLogin, didToggleLaunchAtLogin)
      } footer: {
        Text("Rules only run while Super Mover is open. Closing its window leaves it running.")
      }

      Section {
        Toggle("Show in Dock", isOn: $showsDockIcon)
          .onChange(of: showsDockIcon, didToggleDockIcon)
        Toggle("Show in menu bar", isOn: $showsMenuBarIcon)
      } header: {
        Text("Appearance")
      } footer: {
        Text(visibilityHint)
      }

      Section("Updates") {
        Toggle("Check for updates automatically", isOn: $checksForUpdates)
          .onChange(of: checksForUpdates, didToggleUpdateChecks)
        LabeledContent("Version \(Bundle.main.shortVersion)") {
          Button("Check Now", action: updater.checkForUpdates)
        }
      }
    }
    .formStyle(.grouped)
    .frame(width: Metrics.settingsWidth)
    .fixedSize(horizontal: false, vertical: true)
    .onAppear(perform: readLoginSetting)
    .alert("Something Went Wrong", isPresented: $model.isShowingError) {
    } message: {
      Text(model.errorMessage ?? "")
    }
  }

  private var visibilityHint: String {
    if showsDockIcon || showsMenuBarIcon {
      "Hide both to keep Super Mover completely out of sight while it works."
    } else {
      "Super Mover is hidden. To get back, open it again from the Applications folder; its window has a Settings button at the bottom of the sidebar."
    }
  }

  private func readLoginSetting() {
    isLaunchedAtLogin = model.isLaunchedAtLogin
    checksForUpdates = updater.checksAutomatically
  }

  private func didToggleUpdateChecks(_: Bool, _ isEnabled: Bool) {
    updater.checksAutomatically = isEnabled
  }

  private func didToggleLaunchAtLogin(_: Bool, _ isEnabled: Bool) {
    guard isEnabled != model.isLaunchedAtLogin else { return }
    model.setLaunchedAtLogin(isEnabled)
    // Show what the system actually did, in case the change was refused.
    isLaunchedAtLogin = model.isLaunchedAtLogin
  }

  private func didToggleDockIcon(_: Bool, _ isVisible: Bool) {
    guard !DockIcon.apply(isVisible: isVisible) else { return }
    // Keep the switch truthful when the system refuses the change.
    showsDockIcon = !isVisible
    model.report("The Dock icon could not be \(isVisible ? "shown" : "hidden").")
  }
}
