import Foundation
import Observation
import SuperMoverCore

/// What the main window is showing. Shared with the menu bar commands so every
/// primary action is reachable from the keyboard.
@MainActor
@Observable
final class WindowState {
  var selectedFolderID: UUID?
  var selectedRuleID: UUID?
  var searchText = ""

  /// The rule open in the editor sheet; a rule not yet in the folder is a new one.
  var editedRule: Rule?
  var isAddingFolder = false
  var isPreviewing = false
  var folderPendingRemoval: WatchedFolder?
  var rulePendingDeletion: Rule?

  func addFolder() {
    isAddingFolder = true
  }

  func addRule() {
    guard selectedFolderID != nil else { return }
    // Start with one blank condition and action so the editor shows what a rule is made of.
    editedRule = Rule(conditions: [Condition()], actions: [Action()])
  }

  func preview() {
    guard selectedFolderID != nil else { return }
    isPreviewing = true
  }
}
