import Foundation

/// Reads and writes one Codable value as a JSON file.
public struct JSONFileStore<Value: Codable & Sendable>: Sendable {
  public let url: URL

  public init(url: URL) {
    self.url = url
  }

  /// Returns nil when the file does not exist yet.
  public func load() throws -> Value? {
    guard FileManager.default.fileExists(atPath: url.path) else { return nil }
    return try JSONDecoder().decode(Value.self, from: Data(contentsOf: url))
  }

  public func save(_ value: Value) throws {
    try FileManager.default.createDirectory(
      at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    try encoder.encode(value).write(to: url, options: .atomic)
  }
}

/// Remembers which rule already ran on which file, so a rule is not reapplied
/// until the file's contents or the rule itself change.
public struct MatchLedger: Codable, Sendable {
  struct Entry: Codable, Sendable {
    var modified: Date
    var fingerprint: UInt64
    var ranAt: Date
    /// True when the rule failed after some of its actions had already run.
    var didFail: Bool?
  }

  private var entries: [String: Entry] = [:]

  public init() {}

  public func hasRun(_ rule: Rule, on item: FileItem) -> Bool {
    guard let entry = entries[Self.key(rule, item)] else { return false }
    return entry.fingerprint == Self.fingerprint(of: rule)
      && abs(entry.modified.timeIntervalSince(item.modified ?? .distantPast)) < 0.001
  }

  /// Whether the recorded run of this rule on this file failed partway.
  public func hasFailed(_ rule: Rule, on item: FileItem) -> Bool {
    hasRun(rule, on: item) && entries[Self.key(rule, item)]?.didFail == true
  }

  public mutating func record(_ rule: Rule, on item: FileItem, at date: Date, didFail: Bool = false) {
    entries[Self.key(rule, item)] = Entry(
      modified: item.modified ?? .distantPast, fingerprint: Self.fingerprint(of: rule), ranAt: date,
      didFail: didFail ? true : nil)
  }

  /// Drops the history of rules that no longer exist. History for live rules is never
  /// trimmed, because forgetting it would make a rule act on the same files again.
  public mutating func forgetRules(except ruleIDs: Set<UUID>) {
    let prefixes = Set(ruleIDs.map(\.uuidString))
    entries = entries.filter { key, _ in
      prefixes.contains(String(key.prefix { $0 != "|" }))
    }
  }

  public var count: Int { entries.count }

  private static func key(_ rule: Rule, _ item: FileItem) -> String {
    "\(rule.id.uuidString)|\(item.fileID)"
  }

  /// A hash of what the rule tests and does, stable across launches (FNV-1a).
  /// Renaming or toggling a rule does not change it.
  private static func fingerprint(of rule: Rule) -> UInt64 {
    struct Content: Encodable {
      var matchMode: MatchMode
      var conditions: [Condition]
      var actions: [Action]
    }
    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys
    let content = Content(
      matchMode: rule.matchMode, conditions: rule.conditions, actions: rule.actions)
    let data = (try? encoder.encode(content)) ?? Data()
    return data.reduce(0xcbf2_9ce4_8422_2325) { ($0 ^ UInt64($1)) &* 0x0000_0100_0000_01b3 }
  }
}
