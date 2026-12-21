import AppKit

/// Shows or hides the app's Dock icon while it is running.
@MainActor
enum DockIcon {
  /// The saved preference; the icon shows until the user turns it off.
  static var isVisiblePreference: Bool {
    let defaults = UserDefaults.standard
    return defaults.object(forKey: PreferenceKey.showsDockIcon) == nil || defaults.bool(forKey: PreferenceKey.showsDockIcon)
  }

  /// Returns false if the system refused the change.
  @discardableResult
  static func apply(isVisible: Bool) -> Bool {
    let policy: NSApplication.ActivationPolicy = isVisible ? .regular : .accessory
    guard NSApplication.shared.activationPolicy() != policy else { return true }
    guard NSApplication.shared.setActivationPolicy(policy) else { return false }
    // Changing the policy sends the app to the background; keep its windows in front.
    NSApplication.shared.activate()
    return true
  }
}
