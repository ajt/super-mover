import SwiftUI

/// The menu bar icon: the SM shield, or a pause symbol while rules are paused.
struct MenuBarLabel: View {
  let isPaused: Bool

  var body: some View {
    if isPaused {
      Image(systemName: "pause.circle")
        .accessibilityLabel("Super Mover, paused")
    } else {
      Image(.menuBarIcon)
        .accessibilityLabel("Super Mover")
    }
  }
}
