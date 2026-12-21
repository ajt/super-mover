import Foundation

/// Decides whether a rule's conditions hold for a file.
public struct ConditionEvaluator: Sendable {
  public init() {}

  public func matches(_ rule: Rule, item: FileItem, now: Date) -> Bool {
    // Incomplete rules never match: an empty "name contains" must not match everything,
    // and "none of" an unfinished condition must not either.
    guard rule.isComplete else { return false }
    switch rule.matchMode {
    case .all: return rule.conditions.allSatisfy { matches($0, item: item, now: now) }
    case .any: return rule.conditions.contains { matches($0, item: item, now: now) }
    case .none: return !rule.conditions.contains { matches($0, item: item, now: now) }
    }
  }

  public func matches(_ condition: Condition, item: FileItem, now: Date) -> Bool {
    switch condition.attribute {
    case .name:
      matches(condition, values: [item.name])
    case .fileExtension:
      // "pdf" and ".pdf" mean the same extension, but a regex is used exactly as written:
      // it is validated that way, and stripping the dot from ".+" would break it.
      matches(
        condition, values: [item.fileExtension],
        text: condition.textOperator == .matchesRegex ? condition.text : String(condition.text.trimmingPrefix(".")))
    case .fullName:
      matches(condition, values: [item.fullName])
    case .tags:
      matches(condition, values: item.tags)
    case .sourceURL:
      matches(condition, values: item.sourceURLs)
    case .kind:
      (item.kind == condition.kind) != condition.textOperator.isNegated
    case .size:
      compare(Double(item.size), to: condition.amount * condition.sizeUnit.byteCount, condition)
    case .dateAdded:
      matchesAge(of: item.added, condition, now: now)
    case .dateCreated:
      matchesAge(of: item.created, condition, now: now)
    case .dateModified:
      matchesAge(of: item.modified, condition, now: now)
    case .dateLastOpened:
      matchesAge(of: item.lastOpened, condition, now: now)
    case .anyFile:
      true
    }
  }

  /// Positive operators hold if any value matches; negated ones if no value does.
  private func matches(_ condition: Condition, values: [String], text: String? = nil) -> Bool {
    let text = text ?? condition.text
    let hasMatch = values.contains { matchesPositively(condition.textOperator, $0, text) }
    return hasMatch != condition.textOperator.isNegated
  }

  private func matchesPositively(_ textOperator: TextOperator, _ value: String, _ text: String)
    -> Bool
  {
    switch textOperator {
    case .is, .isNot:
      return value.caseInsensitiveCompare(text) == .orderedSame
    case .contains, .doesNotContain:
      return value.localizedCaseInsensitiveContains(text)
    case .startsWith:
      return value.lowercased().hasPrefix(text.lowercased())
    case .endsWith:
      return value.lowercased().hasSuffix(text.lowercased())
    case .matchesRegex:
      guard let regex = try? Regex(text).ignoresCase() else { return false }
      return value.contains(regex)
    }
  }

  private func compare(_ value: Double, to threshold: Double, _ condition: Condition) -> Bool {
    switch condition.comparison {
    case .lessThan: value < threshold
    case .greaterThan: value > threshold
    }
  }

  /// `greaterThan` means "older than"; `lessThan` means "within the last".
  private func matchesAge(of date: Date?, _ condition: Condition, now: Date) -> Bool {
    guard let date else { return false }
    return compare(
      now.timeIntervalSince(date), to: condition.amount * condition.timeUnit.seconds, condition)
  }
}

/// Expands `{token}` placeholders in rename, subfolder, tag, and message patterns.
/// Shell scripts are never expanded: file names are untrusted text and must not become code.
///
/// Tokens: `{name}`, `{extension}`, `{fullname}`, `{kind}`, and the dates `{created}`,
/// `{modified}`, `{added}`, `{today}`, each optionally with a format: `{created:yyyy-MM}`.
public struct PatternExpander: Sendable {
  public static let tokenHelp =
    "Tokens: {name} {extension} {fullname} {kind} {created} {modified} {added} {today}. "
    + "Dates take a format, e.g. {created:yyyy-MM}. "
    + "Scripts do not use tokens: the file\u{2019}s path is passed as \"$1\"."

  public init() {}

  public func expand(_ pattern: String, item: FileItem, now: Date) -> String {
    pattern.replacing(/\{([a-z]+)(?::([^}]*))?\}/) { match in
      let format = match.output.2.map(String.init) ?? "yyyy-MM-dd"
      let value: String? =
        switch match.output.1 {
        case "name": item.name
        case "extension": item.fileExtension
        case "fullname": item.fullName
        case "kind": item.kind.title
        case "created": item.created.map { formatted($0, format) }
        case "modified": item.modified.map { formatted($0, format) }
        case "added": item.added.map { formatted($0, format) }
        case "today": formatted(now, format)
        default: nil
        }
      guard let value else { return String(match.output.0) }
      // Token values can never introduce path separators.
      return value.replacing("/", with: "-")
    }
  }

  private func formatted(_ date: Date, _ format: String) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = format
    return formatter.string(from: date)
  }
}
