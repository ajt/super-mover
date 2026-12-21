import AppKit
import Observation
import Sparkle

/// Finds and installs newer versions of Super Mover from its GitHub releases, using Sparkle.
@Observable
@MainActor
final class AppUpdater: NSObject {
  /// A version found by a background check that the user hasn't been shown yet.
  private(set) var availableVersion: String?

  @ObservationIgnored private var controller: SPUStandardUpdaterController?

  /// Whether Super Mover looks for a new version on its own, about once a day.
  var checksAutomatically: Bool {
    get { controller?.updater.automaticallyChecksForUpdates ?? false }
    set { controller?.updater.automaticallyChecksForUpdates = newValue }
  }

  /// Starts the scheduled checks. Sparkle needs `self` as its delegate, so this can't be `init`.
  func start() {
    guard controller == nil else { return }
    controller = SPUStandardUpdaterController(
      startingUpdater: true,
      updaterDelegate: nil,
      userDriverDelegate: self
    )
  }

  /// Checks now and always reports back, even when Super Mover is already up to date. If a
  /// background check has an update waiting, this brings it forward instead.
  func checkForUpdates() {
    NSApplication.shared.activate()
    controller?.checkForUpdates(nil)
  }
}

// Super Mover often runs with no window open, and can run with no Dock icon, so an update
// found in the background would otherwise open behind whatever the user is doing, or have
// to steal focus. Instead it is held back and offered in the window and the menus until
// the user asks for it.
extension AppUpdater: SPUStandardUserDriverDelegate {
  nonisolated var supportsGentleScheduledUpdateReminders: Bool {
    true
  }

  /// Sparkle may show the update itself only when it wouldn't interrupt, such as at launch.
  nonisolated func standardUserDriverShouldHandleShowingScheduledUpdate(
    _ update: SUAppcastItem,
    andInImmediateFocus immediateFocus: Bool
  ) -> Bool {
    immediateFocus
  }

  nonisolated func standardUserDriverWillHandleShowingUpdate(
    _ handleShowingUpdate: Bool,
    forUpdate update: SUAppcastItem,
    state: SPUUserUpdateState
  ) {
    guard !handleShowingUpdate else { return }
    let version = update.displayVersionString
    Task { @MainActor in
      availableVersion = version
    }
  }

  nonisolated func standardUserDriverDidReceiveUserAttention(forUpdate update: SUAppcastItem) {
    Task { @MainActor in
      availableVersion = nil
    }
  }

  nonisolated func standardUserDriverWillFinishUpdateSession() {
    Task { @MainActor in
      availableVersion = nil
    }
  }
}
