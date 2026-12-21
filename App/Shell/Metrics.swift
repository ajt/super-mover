import Foundation

/// Shared layout constants, on the 8-point grid macOS uses.
enum Metrics {
  static let tightSpacing = 4.0
  static let spacing = 8.0
  static let sectionSpacing = 16.0
  static let contentPadding = 20.0

  /// Leading pickers in editor rows share a width so the rows line up in columns.
  static let conditionPickerWidth = 160.0
  static let actionPickerWidth = 190.0
  static let amountFieldWidth = 70.0

  static let sidebarMinWidth = 200.0
  static let sidebarIdealWidth = 220.0
  static let sidebarMaxWidth = 280.0

  static let mainWindowSize = CGSize(width: 860, height: 520)
  static let activityWindowSize = CGSize(width: 620, height: 420)
  static let editorMinSize = CGSize(width: 720, height: 480)
  static let previewMinSize = CGSize(width: 560, height: 400)
  static let settingsWidth = 420.0
}
