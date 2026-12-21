import Foundation
import UniformTypeIdentifiers
import os

/// What one rule did (or, in a dry run, would do) to one file.
public struct RuleRun: Identifiable, Sendable {
  public let id = UUID()
  public var date: Date
  public var originalURL: URL
  /// Where the file ended up; nil once it has been trashed or removed.
  public var finalURL: URL?
  public var ruleID: UUID
  public var ruleName: String
  public var steps: [String]
  public var notifications: [String]
  public var errorMessage: String?
}

public struct ScanResult: Sendable {
  public var runs: [RuleRun] = []
  /// True when some files were skipped because they are still being written.
  public var hasPendingItems = false
  /// Set when the folder itself could not be read (missing, or no permission).
  public var errorMessage: String?
}

public enum ActionError: LocalizedError, Equatable {
  case sameFolder
  case invalidName(String)
  case invalidSubfolder(String)
  case scriptFailed(status: Int32, output: String)
  case scriptTimedOut
  case stranded(path: String, reason: String)

  public var errorDescription: String? {
    switch self {
    case .sameFolder:
      "The file is already in the destination folder."
    case .invalidName(let name):
      "“\(name)” is not a valid file name."
    case .invalidSubfolder(let path):
      "“\(path)” is not a valid subfolder."
    case .scriptFailed(let status, let output):
      "Script exited with status \(status). \(output)"
    case .scriptTimedOut:
      "Script timed out and was stopped."
    case .stranded(let path, let reason):
      "The file could not be put in place and was left at \(path). \(reason)"
    }
  }
}

/// Applies a folder's rules to its top-level items.
///
/// For each item the first enabled rule whose conditions match runs, and matching stops,
/// unless that rule includes "Continue matching rules". A rule is not reapplied to a file
/// it already handled until the file's contents or the rule change. If an action fails,
/// the rule's remaining actions are skipped. A rule that failed on its first action is
/// retried on the next scan; one that failed partway is not, because repeating its
/// earlier actions (copying the file again, say) on every scan would do damage.
public struct RuleEngine: Sendable {
  private static let inProgressExtensions: Set = ["download", "crdownload", "part", "partial"]

  /// In a dry run nothing on disk is touched; the runs describe what would happen.
  public var isDryRun: Bool
  /// Files modified more recently than this are left for a later scan.
  public var settleInterval: TimeInterval
  public var scriptTimeout: TimeInterval

  private let evaluator = ConditionEvaluator()
  private let expander = PatternExpander()

  public init(isDryRun: Bool = false, settleInterval: TimeInterval = 3, scriptTimeout: TimeInterval = 60) {
    self.isDryRun = isDryRun
    self.settleInterval = settleInterval
    self.scriptTimeout = scriptTimeout
  }

  public func scan(_ folder: WatchedFolder, ledger: inout MatchLedger, now: Date = .now) -> ScanResult {
    var result = ScanResult()
    let urls: [URL]
    do {
      urls = try FileManager.default.contentsOfDirectory(
        at: folder.url, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
    } catch {
      result.errorMessage = error.localizedDescription
      return result
    }
    for url in urls.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
      // Stop between files when the caller cancels, e.g. because rules were just paused.
      if Task.isCancelled {
        result.hasPendingItems = true
        break
      }
      guard let item = try? FileItem(contentsOf: url) else { continue }
      if isStillBeingWritten(item, now: now) {
        result.hasPendingItems = true
        continue
      }
      result.runs += process(item, in: folder, ledger: &ledger, now: now)
    }
    return result
  }

  public func process(_ item: FileItem, in folder: WatchedFolder, ledger: inout MatchLedger, now: Date = .now)
    -> [RuleRun]
  {
    var runs: [RuleRun] = []
    var item = item
    let folderPath = folder.url.standardizedFileURL.path
    for rule in folder.rules where rule.isEnabled {
      guard evaluator.matches(rule, item: item, now: now) else { continue }
      if !ledger.hasRun(rule, on: item) {
        var (run, result) = execute(rule, on: item, in: folder, now: now)
        if isDryRun {
          runs.append(run)
          // Carry the simulated item forward, tags included, so later rules are
          // previewed against what the live run would see.
          guard run.errorMessage == nil, let result else { break }
          item = result
        } else {
          let reloaded = result.flatMap { try? FileItem(contentsOf: $0.url) }
          if run.errorMessage != nil, !run.steps.isEmpty {
            run.errorMessage?.append(
              " Earlier steps were already done, so this rule will not try this file again until the file or the rule changes.")
          }
          runs.append(run)
          if let reloaded, run.errorMessage == nil || !run.steps.isEmpty {
            ledger.record(rule, on: reloaded, at: now, didFail: run.errorMessage != nil)
          }
          guard run.errorMessage == nil, let reloaded else { break }
          item = reloaded
        }
        // Once the item has left the watched folder, its rules no longer apply.
        guard item.url.deletingLastPathComponent().standardizedFileURL.path == folderPath else { break }
      }
      // A rule that failed partway never reached its "continue", so later rules must not
      // act on the file either: a failed backup must not be followed by a Trash rule.
      guard !ledger.hasFailed(rule, on: item), rule.actions.contains(where: { $0.type == .continueMatching })
      else { break }
    }
    return runs
  }

  private func isStillBeingWritten(_ item: FileItem, now: Date) -> Bool {
    if Self.inProgressExtensions.contains(item.fileExtension.lowercased()) { return true }
    guard !item.isDirectory, let modified = item.modified else { return false }
    return now.timeIntervalSince(modified) < settleInterval
  }

  // MARK: - Actions

  private struct Context {
    var item: FileItem
    var isGone = false
    var steps: [String] = []
    var notifications: [String] = []
  }

  private enum Relocation { case move, copy, rename }

  /// Returns the run and the item as the actions left it, or nil once it is gone.
  private func execute(_ rule: Rule, on item: FileItem, in folder: WatchedFolder, now: Date) -> (RuleRun, FileItem?) {
    var context = Context(item: item)
    var errorMessage: String?
    do {
      for action in rule.actions where !context.isGone {
        try perform(action, &context, in: folder, now: now)
      }
    } catch {
      errorMessage = error.localizedDescription
    }
    let run = RuleRun(
      date: now,
      originalURL: item.url,
      finalURL: context.isGone ? nil : context.item.url,
      ruleID: rule.id,
      ruleName: rule.name,
      steps: context.steps,
      notifications: context.notifications,
      errorMessage: errorMessage
    )
    return (run, context.isGone ? nil : context.item)
  }

  private func perform(_ action: Action, _ context: inout Context, in folder: WatchedFolder, now: Date) throws {
    let expanded = expander.expand(action.pattern, item: context.item, now: now)
      .trimmingCharacters(in: .whitespacesAndNewlines)
    switch action.type {
    case .move, .copy:
      let path = (action.destination.trimmingCharacters(in: .whitespaces) as NSString).expandingTildeInPath
      try relocate(
        &context,
        action.type == .move ? .move : .copy,
        to: URL(fileURLWithPath: path, isDirectory: true),
        named: context.item.fullName,
        policy: action.collision
      )

    case .rename:
      guard !expanded.isEmpty, !expanded.contains("/"), expanded != ".", expanded != ".." else {
        throw ActionError.invalidName(expanded)
      }
      try relocate(
        &context, .rename, to: context.item.url.deletingLastPathComponent(), named: expanded,
        policy: action.collision)

    case .sortIntoSubfolder:
      let components = expanded.split(separator: "/")
        .map { $0.trimmingCharacters(in: .whitespaces) }
        .filter { !$0.isEmpty }
      guard !components.isEmpty, !components.contains(where: { $0 == "." || $0 == ".." }) else {
        throw ActionError.invalidSubfolder(expanded)
      }
      let directory = components.reduce(folder.url) { $0.appending(path: $1, directoryHint: .isDirectory) }
      // An existing component may be a symlink that leads out of the watched folder.
      let root = folder.url.resolvingSymlinksInPath().path
      let resolved = Self.resolvedExistingAncestor(of: directory)
      guard resolved == root || resolved.hasPrefix(root + "/") else {
        throw ActionError.invalidSubfolder(expanded)
      }
      try relocate(&context, .move, to: directory, named: context.item.fullName, policy: action.collision)

    case .addTags, .removeTags:
      let names = expanded.split(separator: ",")
        .map { $0.trimmingCharacters(in: .whitespaces) }
        .filter { !$0.isEmpty }
      let current = context.item.tags
      let tags =
        if action.type == .addTags {
          current + names.filter { !current.contains($0) }
        } else {
          current.filter { !names.contains($0) }
        }
      if !isDryRun {
        try (context.item.url as NSURL).setResourceValue(tags as NSArray, forKey: .tagNamesKey)
      }
      context.item.tags = tags
      let verb = action.type == .addTags ? "Add" : "Remove"
      context.steps.append("\(verb) tags: \(names.joined(separator: ", "))")

    case .trash:
      if !isDryRun {
        try FileManager.default.trashItem(at: context.item.url, resultingItemURL: nil)
      }
      context.isGone = true
      context.steps.append("Move to Trash")

    case .runShellScript:
      if !isDryRun {
        // The script text is passed through untouched. Expanding tokens into it would let
        // a file's name be executed as shell code; scripts read "$1" instead.
        try runScript(action.pattern, on: context.item.url, in: folder)
        context.isGone = !FileManager.default.fileExists(atPath: context.item.url.path)
      }
      context.steps.append("Run shell script")

    case .notify:
      context.notifications.append(expanded)
      context.steps.append("Notify: \(expanded)")

    case .continueMatching, .ignore:
      break
    }
  }

  private func relocate(
    _ context: inout Context,
    _ relocation: Relocation,
    to directory: URL,
    named name: String,
    policy: CollisionPolicy
  ) throws {
    let fileManager = FileManager.default
    let source = context.item.url
    var target = directory.appending(path: name, directoryHint: .notDirectory)
    let sourcePath = Self.canonicalPath(source)
    let targetPath = Self.canonicalPath(target)
    let isSameFile = targetPath == sourcePath
    let isCaseChangeOnly = !isSameFile && targetPath.lowercased() == sourcePath.lowercased()
    var replacesExisting = false

    if isSameFile {
      switch relocation {
      case .rename: return
      // A copy left in the watched folder would match the rule again on the next scan,
      // and so would its copy, without end.
      case .move, .copy: throw ActionError.sameFolder
      }
    }

    if !isCaseChangeOnly, fileManager.fileExists(atPath: target.path) {
      switch policy {
      case .skip:
        context.steps.append("Skip: “\(name)” already exists in \(Self.displayPath(directory))")
        return
      case .rename:
        target = Self.uniqueURL(for: target)
      case .replace:
        replacesExisting = true
      }
    }

    if !isDryRun {
      try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
      // When replacing, bring the incoming file in beside the target first, so a failed
      // copy or move leaves the existing file where it was.
      let arrival =
        if replacesExisting {
          directory.appending(path: ".\(UUID().uuidString).supermover-incoming", directoryHint: .notDirectory)
        } else {
          target
        }
      switch relocation {
      case .move, .rename: try fileManager.moveItem(at: source, to: arrival)
      case .copy: try fileManager.copyItem(at: source, to: arrival)
      }
      if replacesExisting {
        // Swap the two in one step, keeping the old file under a hidden name until the
        // swap has succeeded; only then does it go to the Trash.
        let backupName = ".\(UUID().uuidString).supermover-replaced"
        do {
          _ = try fileManager.replaceItemAt(
            target, withItemAt: arrival, backupItemName: backupName,
            options: [.usingNewMetadataOnly, .withoutDeletingBackupItem])
        } catch {
          // The existing file is untouched. Put the incoming one back where it came from.
          do {
            switch relocation {
            case .move, .rename: try fileManager.moveItem(at: arrival, to: source)
            case .copy: try fileManager.removeItem(at: arrival)
            }
          } catch {
            throw ActionError.stranded(path: arrival.path, reason: error.localizedDescription)
          }
          throw error
        }
        let backup = directory.appending(path: backupName, directoryHint: .notDirectory)
        if fileManager.fileExists(atPath: backup.path) {
          do {
            try fileManager.trashItem(at: backup, resultingItemURL: nil)
          } catch {
            throw ActionError.stranded(path: backup.path, reason: "The replaced file could not be moved to the Trash.")
          }
        }
      }
    }

    switch relocation {
    case .move:
      context.item.url = target
      context.steps.append("Move to \(Self.displayPath(target))")
    case .rename:
      context.item.url = target
      if !context.item.isDirectory {
        // A new extension can change the kind; keep it current so a preview of later
        // rules agrees with the live run, which re-reads the file.
        context.item.kind = FileItem.kind(
          for: UTType(filenameExtension: target.pathExtension), isDirectory: false, isPackage: false)
      }
      context.steps.append("Rename to \(target.lastPathComponent)")
    case .copy:
      context.steps.append("Copy to \(Self.displayPath(target))")
    }
  }

  /// Runs the script with zsh. The file's path is `$1` and `$SUPER_MOVER_FILE`.
  private func runScript(_ script: String, on url: URL, in folder: WatchedFolder) throws {
    let process = Process()
    let errorPipe = Pipe()
    process.executableURL = URL(fileURLWithPath: "/bin/zsh")
    process.arguments = ["-c", script, "super-mover", url.path]
    process.currentDirectoryURL = folder.url
    process.environment = ProcessInfo.processInfo.environment.merging(["SUPER_MOVER_FILE": url.path]) { $1 }
    process.standardOutput = FileHandle.nullDevice
    process.standardError = errorPipe
    try process.run()

    let deadline = Date.now.addingTimeInterval(scriptTimeout)
    while process.isRunning {
      if Date.now > deadline {
        process.terminate()
        throw ActionError.scriptTimedOut
      }
      Thread.sleep(forTimeInterval: 0.05)
    }
    guard process.terminationStatus == 0 else {
      let data = (try? errorPipe.fileHandleForReading.readToEnd()) ?? Data()
      let output = String(decoding: data.prefix(500), as: UTF8.self)
        .trimmingCharacters(in: .whitespacesAndNewlines)
      throw ActionError.scriptFailed(status: process.terminationStatus, output: output)
    }
  }

  private static func uniqueURL(for url: URL) -> URL {
    let directory = url.deletingLastPathComponent()
    let base = url.deletingPathExtension().lastPathComponent
    let suffix = url.pathExtension.isEmpty ? "" : ".\(url.pathExtension)"
    var counter = 2
    while true {
      let candidate = directory.appending(path: "\(base) \(counter)\(suffix)", directoryHint: .notDirectory)
      if !FileManager.default.fileExists(atPath: candidate.path) { return candidate }
      counter += 1
    }
  }

  /// The path with symlinks in the parent folders resolved, so two routes to one
  /// file compare equal. The last component is kept as is: it may itself be a symlink.
  private static func canonicalPath(_ url: URL) -> String {
    url.deletingLastPathComponent().resolvingSymlinksInPath()
      .appending(path: url.lastPathComponent, directoryHint: .notDirectory).path
  }

  /// The real location of the deepest part of the path that already exists.
  private static func resolvedExistingAncestor(of url: URL) -> String {
    var url = url
    while !FileManager.default.fileExists(atPath: url.path), url.pathComponents.count > 1 {
      url = url.deletingLastPathComponent()
    }
    return url.resolvingSymlinksInPath().path
  }

  private static func displayPath(_ url: URL) -> String {
    (url.path as NSString).abbreviatingWithTildeInPath
  }
}

/// Serializes scans and owns the persisted match ledger.
public actor RuleRunner {
  private static let logger = Logger(subsystem: "com.supermover.app", category: "RuleRunner")

  private let store: JSONFileStore<MatchLedger>?
  private var ledger: MatchLedger?

  /// Pass nil to keep the ledger in memory only.
  public init(ledgerURL: URL?) {
    store = ledgerURL.map { JSONFileStore(url: $0) }
  }

  public func scan(_ folder: WatchedFolder) -> ScanResult {
    var ledger = loadedLedger()
    let result = RuleEngine().scan(folder, ledger: &ledger)
    self.ledger = ledger
    if !result.runs.isEmpty {
      do {
        try store?.save(ledger)
      } catch {
        Self.logger.error("Could not save ledger: \(error.localizedDescription, privacy: .public)")
      }
    }
    return result
  }

  /// Drops the stored history of rules that have been deleted.
  public func forgetRules(except ruleIDs: Set<UUID>) {
    var ledger = loadedLedger()
    let countBefore = ledger.count
    ledger.forgetRules(except: ruleIDs)
    guard ledger.count != countBefore else { return }
    self.ledger = ledger
    do {
      try store?.save(ledger)
    } catch {
      Self.logger.error("Could not save ledger: \(error.localizedDescription, privacy: .public)")
    }
  }

  /// Reports what a scan would do right now, without touching any file.
  public func preview(_ folder: WatchedFolder) -> ScanResult {
    var ledger = loadedLedger()
    return RuleEngine(isDryRun: true, settleInterval: 0).scan(folder, ledger: &ledger)
  }

  private func loadedLedger() -> MatchLedger {
    if let ledger { return ledger }
    let loaded = (try? store?.load()) ?? MatchLedger()
    ledger = loaded
    return loaded
  }
}
