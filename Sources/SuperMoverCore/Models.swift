import Foundation

// MARK: - Configuration

public struct Configuration: Codable, Hashable, Sendable {
  public var folders: [WatchedFolder]
  public var isPaused: Bool

  public init(folders: [WatchedFolder] = [], isPaused: Bool = false) {
    self.folders = folders
    self.isPaused = isPaused
  }
}

public struct WatchedFolder: Codable, Identifiable, Hashable, Sendable {
  public var id: UUID
  public var path: String
  public var isEnabled: Bool
  public var rules: [Rule]

  public init(id: UUID = UUID(), path: String, isEnabled: Bool = true, rules: [Rule] = []) {
    self.id = id
    self.path = path
    self.isEnabled = isEnabled
    self.rules = rules
  }

  public var url: URL { URL(fileURLWithPath: path, isDirectory: true) }
  public var displayName: String { url.lastPathComponent }
}

// MARK: - Rule

public struct Rule: Codable, Identifiable, Hashable, Sendable {
  public var id: UUID
  public var name: String
  /// New rules start disabled so a half-edited rule can never touch files.
  public var isEnabled: Bool
  public var matchMode: MatchMode
  public var conditions: [Condition]
  public var actions: [Action]

  public init(
    id: UUID = UUID(),
    name: String = "Untitled Rule",
    isEnabled: Bool = false,
    matchMode: MatchMode = .all,
    conditions: [Condition] = [],
    actions: [Action] = []
  ) {
    self.id = id
    self.name = name
    self.isEnabled = isEnabled
    self.matchMode = matchMode
    self.conditions = conditions
    self.actions = actions
  }

  /// A rule only ever runs when every condition and action is fully filled in.
  public var isComplete: Bool {
    !conditions.isEmpty && !actions.isEmpty
      && conditions.allSatisfy(\.isComplete) && actions.allSatisfy(\.isComplete)
  }
}

public enum MatchMode: String, Codable, CaseIterable, Sendable {
  case all, any, none

  public var title: String {
    switch self {
    case .all: "all"
    case .any: "any"
    case .none: "none"
    }
  }
}

// MARK: - Condition

public enum ConditionAttribute: String, Codable, CaseIterable, Sendable {
  case name, fileExtension, fullName, kind, size
  case dateAdded, dateCreated, dateModified, dateLastOpened
  case tags, sourceURL, anyFile

  public enum ValueType: Sendable { case text, kind, size, date, none }

  public var valueType: ValueType {
    switch self {
    case .name, .fileExtension, .fullName, .tags, .sourceURL: .text
    case .kind: .kind
    case .size: .size
    case .dateAdded, .dateCreated, .dateModified, .dateLastOpened: .date
    case .anyFile: .none
    }
  }

  public var title: String {
    switch self {
    case .name: "Name"
    case .fileExtension: "Extension"
    case .fullName: "Full Name"
    case .kind: "Kind"
    case .size: "Size"
    case .dateAdded: "Date Added"
    case .dateCreated: "Date Created"
    case .dateModified: "Date Modified"
    case .dateLastOpened: "Date Last Opened"
    case .tags: "Tags"
    case .sourceURL: "Source URL"
    case .anyFile: "Any File"
    }
  }
}

public enum TextOperator: String, Codable, CaseIterable, Sendable {
  case `is`, isNot, contains, doesNotContain, startsWith, endsWith, matchesRegex

  public var isNegated: Bool {
    switch self {
    case .isNot, .doesNotContain: true
    case .is, .contains, .startsWith, .endsWith, .matchesRegex: false
    }
  }

  public var title: String {
    switch self {
    case .is: "is"
    case .isNot: "is not"
    case .contains: "contains"
    case .doesNotContain: "does not contain"
    case .startsWith: "starts with"
    case .endsWith: "ends with"
    case .matchesRegex: "matches regex"
    }
  }
}

public enum Comparison: String, Codable, CaseIterable, Sendable {
  case lessThan, greaterThan
}

public enum SizeUnit: String, Codable, CaseIterable, Sendable {
  case bytes, kilobytes, megabytes, gigabytes

  public var byteCount: Double {
    switch self {
    case .bytes: 1
    case .kilobytes: 1_000
    case .megabytes: 1_000_000
    case .gigabytes: 1_000_000_000
    }
  }

  public var title: String {
    switch self {
    case .bytes: "bytes"
    case .kilobytes: "KB"
    case .megabytes: "MB"
    case .gigabytes: "GB"
    }
  }
}

public enum TimeUnit: String, Codable, CaseIterable, Sendable {
  case minutes, hours, days, weeks, months

  public var seconds: TimeInterval {
    switch self {
    case .minutes: 60
    case .hours: 3_600
    case .days: 86_400
    case .weeks: 604_800
    case .months: 2_592_000
    }
  }

  public var title: String { rawValue }
}

public enum FileKind: String, Codable, CaseIterable, Sendable {
  case folder, application, pdf, image, movie, audio, diskImage, archive, document, text, other

  public var title: String {
    switch self {
    case .folder: "Folder"
    case .application: "Application"
    case .pdf: "PDF"
    case .image: "Image"
    case .movie: "Movie"
    case .audio: "Audio"
    case .diskImage: "Disk Image"
    case .archive: "Archive"
    case .document: "Document"
    case .text: "Text"
    case .other: "Other"
    }
  }
}

/// One test against a file. Flat so it maps directly onto an editor row;
/// only the fields relevant to `attribute.valueType` are read.
public struct Condition: Codable, Identifiable, Hashable, Sendable {
  public var id: UUID
  public var attribute: ConditionAttribute
  /// Text attributes use any operator; `kind` uses only `is` / `isNot`.
  public var textOperator: TextOperator
  public var text: String
  /// Size: smaller / larger than. Dates: within the last / older than.
  public var comparison: Comparison
  public var amount: Double
  public var sizeUnit: SizeUnit
  public var timeUnit: TimeUnit
  public var kind: FileKind

  public init(
    id: UUID = UUID(),
    attribute: ConditionAttribute = .name,
    textOperator: TextOperator = .contains,
    text: String = "",
    comparison: Comparison = .greaterThan,
    amount: Double = 1,
    sizeUnit: SizeUnit = .megabytes,
    timeUnit: TimeUnit = .days,
    kind: FileKind = .pdf
  ) {
    self.id = id
    self.attribute = attribute
    self.textOperator = textOperator
    self.text = text
    self.comparison = comparison
    self.amount = amount
    self.sizeUnit = sizeUnit
    self.timeUnit = timeUnit
    self.kind = kind
  }

  public var isComplete: Bool {
    switch attribute.valueType {
    case .text:
      // A regex that does not compile makes the whole rule incomplete. Treating it as
      // "no match" instead would let a "none of" rule match every file after a typo.
      !text.trimmingCharacters(in: .whitespaces).isEmpty
        && (textOperator != .matchesRegex || (try? Regex(text)) != nil)
    case .size, .date: amount >= 0
    case .kind, .none: true
    }
  }
}

// MARK: - Action

public enum ActionType: String, Codable, CaseIterable, Sendable {
  case move, copy, rename, sortIntoSubfolder, addTags, removeTags
  case trash, runShellScript, notify, continueMatching, ignore

  public var title: String {
    switch self {
    case .move: "Move to folder"
    case .copy: "Copy to folder"
    case .rename: "Rename"
    case .sortIntoSubfolder: "Sort into subfolder"
    case .addTags: "Add tags"
    case .removeTags: "Remove tags"
    case .trash: "Move to Trash"
    case .runShellScript: "Run shell script"
    case .notify: "Show notification"
    case .continueMatching: "Continue matching rules"
    case .ignore: "Ignore"
    }
  }

  public var usesDestination: Bool {
    switch self {
    case .move, .copy: true
    case .rename, .sortIntoSubfolder, .addTags, .removeTags, .trash, .runShellScript, .notify,
         .continueMatching, .ignore: false
    }
  }

  public var usesPattern: Bool {
    switch self {
    case .rename, .sortIntoSubfolder, .addTags, .removeTags, .runShellScript, .notify: true
    case .move, .copy, .trash, .continueMatching, .ignore: false
    }
  }

  public var usesCollisionPolicy: Bool {
    switch self {
    case .move, .copy, .rename, .sortIntoSubfolder: true
    case .addTags, .removeTags, .trash, .runShellScript, .notify, .continueMatching, .ignore: false
    }
  }
}

public enum CollisionPolicy: String, Codable, CaseIterable, Sendable {
  case rename, replace, skip

  public var title: String {
    switch self {
    case .rename: "keep both"
    case .replace: "replace (old goes to Trash)"
    case .skip: "skip"
    }
  }
}

public struct Action: Codable, Identifiable, Hashable, Sendable {
  public var id: UUID
  public var type: ActionType
  /// Target folder for move / copy. A leading `~` is expanded.
  public var destination: String
  /// New name, subfolder path, tag list, script, or message, depending on `type`.
  public var pattern: String
  public var collision: CollisionPolicy

  public init(
    id: UUID = UUID(),
    type: ActionType = .move,
    destination: String = "",
    pattern: String = "",
    collision: CollisionPolicy = .rename
  ) {
    self.id = id
    self.type = type
    self.destination = destination
    self.pattern = pattern
    self.collision = collision
  }

  public var isComplete: Bool {
    if type.usesDestination, destination.trimmingCharacters(in: .whitespaces).isEmpty { return false }
    if type.usesPattern, pattern.trimmingCharacters(in: .whitespaces).isEmpty { return false }
    return true
  }
}
