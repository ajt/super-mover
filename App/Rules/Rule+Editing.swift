import Foundation
import SuperMoverCore

// Presentation helpers for the rule list and editor.

extension Rule {
  /// One line describing what the rule tests and does.
  var summary: String {
    let separator =
      switch matchMode {
      case .all: " and "
      case .any: " or "
      case .none: ", "
      }
    let conditionText = conditions.lazy.map(\.summary).joined(separator: separator)
    let actionText = actions.lazy.map(\.summary).joined(separator: ", then ")
    return "\(matchMode == .none ? "None of: " : "")\(conditionText) → \(actionText)"
  }

  /// A disabled copy with fresh identities, so it shares no match history with the original.
  func duplicated() -> Rule {
    var copy = self
    copy.id = UUID()
    copy.name = "\(name) copy"
    copy.isEnabled = false
    copy.conditions = conditions.map { condition in
      var condition = condition
      condition.id = UUID()
      return condition
    }
    copy.actions = actions.map { action in
      var action = action
      action.id = UUID()
      return action
    }
    return copy
  }
}

extension Condition {
  /// Kind conditions only distinguish "is" from "is not".
  var isNegated: Bool {
    get { textOperator.isNegated }
    set { textOperator = newValue ? .isNot : .is }
  }

  var summary: String {
    let amountText = amount.formatted()
    switch attribute.valueType {
    case .text:
      return "\(attribute.title) \(textOperator.title) “\(text)”"
    case .kind:
      return "Kind \(isNegated ? "is not" : "is") \(kind.title)"
    case .size:
      return "Size is \(comparison == .greaterThan ? "larger" : "smaller") than \(amountText) \(sizeUnit.title)"
    case .date:
      let relation = comparison == .greaterThan ? "is older than" : "is within the last"
      return "\(attribute.title) \(relation) \(amountText) \(timeUnit.title)"
    case .none:
      return "Any file"
    }
  }
}

extension Action {
  var summary: String {
    if type.usesDestination {
      "\(type.title) \(destination)"
    } else if type.usesPattern, type != .runShellScript {
      "\(type.title) “\(pattern)”"
    } else {
      type.title
    }
  }
}

extension ActionType {
  /// Placeholder for the action's field, or an explanation when it has none.
  var prompt: String {
    switch self {
    case .move, .copy: "~/Documents/Receipts"
    case .rename: "{created} {name}.{extension}"
    case .sortIntoSubfolder: "{kind}/{created:yyyy-MM}"
    case .addTags, .removeTags: "Tag, Another Tag"
    case .runShellScript: "open -a Preview \"$1\""
    case .notify: "Filed {fullname}"
    case .trash: "The file can be put back from the Trash."
    case .continueMatching: "Later rules may also act on this file."
    case .ignore: "Do nothing, and keep later rules away from this file."
    }
  }
}
