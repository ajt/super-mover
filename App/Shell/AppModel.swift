import Foundation
import Observation
import ServiceManagement
import SuperMoverCore
import UserNotifications
import os

/// Owns the configuration, watches the folders, and runs the rules.
@MainActor
@Observable
final class AppModel {
  private static let logger = Logger(subsystem: "com.supermover.app", category: "AppModel")
  private static let activityLimit = 500
  private static let rescanInterval = Duration.seconds(60)

  /// `SUPER_MOVER_SUPPORT_DIR` points a test launch at a separate set of rules.
  private static var supportDirectory: URL {
    if let override = ProcessInfo.processInfo.environment["SUPER_MOVER_SUPPORT_DIR"] {
      return URL(fileURLWithPath: override, isDirectory: true)
    }
    return URL.applicationSupportDirectory.appending(path: "SuperMover", directoryHint: .isDirectory)
  }

  /// Every change is saved immediately and re-evaluated against the watched folders.
  var configuration = Configuration() {
    didSet { configurationDidChange(from: oldValue) }
  }

  private(set) var activity: [ActivityEntry] = []
  /// Folders that could not be read on the last scan, with the reason.
  private(set) var folderErrors: [UUID: String] = [:]
  private(set) var loadError: String?
  /// A failure the user needs to hear about, shown as an alert.
  private(set) var errorMessage: String?
  var isShowingError = false
  /// Goes up each time the main window should be brought back, e.g. when the app is reopened.
  private(set) var mainWindowRequestCount = 0

  private let store = JSONFileStore<Configuration>(url: supportDirectory.appending(path: "config.json"))
  private let runner = RuleRunner(ledgerURL: supportDirectory.appending(path: "ledger.json"))
  private var isStarted = false
  private var monitors: [UUID: FolderMonitor] = [:]
  private var pendingScans: [UUID: Task<Void, Never>] = [:]
  /// Scans run one at a time, in order; this is the most recently queued one.
  private var lastQueuedScan: Task<Void, Never>?
  /// Every scan that is queued or running, so a configuration change can cancel them.
  private var queuedScans: [UUID: Task<Void, Never>] = [:]
  private var rescanTask: Task<Void, Never>?
  private var reportedFailures: Set<String> = []

  var isLaunchedAtLogin: Bool {
    SMAppService.mainApp.status == .enabled
  }

  func start() {
    guard !isStarted else { return }
    do {
      if let saved = try store.load() {
        configuration = saved
      }
    } catch {
      // Keep the unreadable file rather than overwriting it with an empty configuration.
      let backup = store.url.deletingLastPathComponent().appending(path: "config.unreadable.json")
      try? FileManager.default.removeItem(at: backup)
      try? FileManager.default.moveItem(at: store.url, to: backup)
      loadError = "The saved rules could not be read and were set aside as \(backup.path). \(error.localizedDescription)"
      Self.logger.error("Could not load configuration: \(error.localizedDescription, privacy: .public)")
    }
    isStarted = true
    syncMonitors()
    scanAll()
    rescanTask = Task { [weak self] in
      // Time-based conditions ("older than 3 days") become true without any file event.
      while !Task.isCancelled {
        try? await Task.sleep(for: Self.rescanInterval)
        // Also picks up folders that were missing or unreadable earlier.
        self?.syncMonitors()
        self?.scanAll()
      }
    }
  }

  // MARK: - Editing

  func folder(_ id: UUID?) -> WatchedFolder? {
    configuration.folders.first { $0.id == id }
  }

  @discardableResult
  func addFolder(at url: URL) -> UUID {
    let path = url.standardizedFileURL.path
    if let existing = configuration.folders.first(where: { $0.path == path }) {
      return existing.id
    }
    let folder = WatchedFolder(path: path)
    configuration.folders.append(folder)
    return folder.id
  }

  func removeFolder(_ id: UUID) {
    configuration.folders.removeAll { $0.id == id }
    folderErrors[id] = nil
  }

  func updateFolder(_ id: UUID, _ update: (inout WatchedFolder) -> Void) {
    guard let index = configuration.folders.firstIndex(where: { $0.id == id }) else { return }
    update(&configuration.folders[index])
  }

  /// Replaces the rule with the same id, or appends it when it is new.
  func saveRule(_ rule: Rule, in folderID: UUID) {
    updateFolder(folderID) { folder in
      if let index = folder.rules.firstIndex(where: { $0.id == rule.id }) {
        folder.rules[index] = rule
      } else {
        folder.rules.append(rule)
      }
    }
  }

  /// The folder with this id, readable and writable so views can bind to it.
  /// `fallback` is returned for the instant between a folder's removal and its view going away.
  subscript(folder id: UUID, default fallback: WatchedFolder) -> WatchedFolder {
    get { folder(id) ?? fallback }
    set { updateFolder(id) { $0 = newValue } }
  }

  func requestMainWindow() {
    mainWindowRequestCount += 1
  }

  func togglePaused() {
    configuration.isPaused.toggle()
  }

  func clearActivity() {
    activity.removeAll()
  }

  func setLaunchedAtLogin(_ isEnabled: Bool) {
    do {
      if isEnabled {
        try SMAppService.mainApp.register()
      } else {
        try SMAppService.mainApp.unregister()
      }
    } catch {
      report("Super Mover could not change its login setting. \(error.localizedDescription)")
    }
  }

  // MARK: - Running rules

  func scanAll() {
    for folder in configuration.folders {
      scheduleScan(of: folder.id, after: .zero)
    }
  }

  /// What the folder's enabled rules would do right now. Touches no files.
  func preview(_ folder: WatchedFolder) async -> ScanResult {
    await runner.preview(folder)
  }

  private func configurationDidChange(from oldValue: Configuration) {
    guard isStarted, configuration != oldValue else { return }
    do {
      try store.save(configuration)
    } catch {
      report("Your rules could not be saved, so this change will be lost when Super Mover quits. \(error.localizedDescription)")
    }
    // Scans that are waiting are dropped, and a running one stops before its next file,
    // so nothing more is done under rules the user has just paused, disabled, or edited.
    for scan in queuedScans.values {
      scan.cancel()
    }
    let ruleIDs = Set(configuration.folders.lazy.flatMap(\.rules).map(\.id))
    Task {
      await runner.forgetRules(except: ruleIDs)
    }
    syncMonitors()
    scanAll()
  }

  private func syncMonitors() {
    let activeFolders = configuration.isPaused ? [] : configuration.folders.filter(\.isEnabled)
    for (id, monitor) in monitors where !activeFolders.contains(where: { $0.id == id }) {
      monitor.stop()
      monitors[id] = nil
    }
    for folder in activeFolders where monitors[folder.id] == nil {
      let id = folder.id
      monitors[id] = FolderMonitor(url: folder.url) { [weak self] in
        self?.scheduleScan(of: id, after: .seconds(2))
      }
    }
  }

  /// Coalesces bursts of file events into one scan.
  private func scheduleScan(of id: UUID, after delay: Duration) {
    pendingScans[id]?.cancel()
    pendingScans[id] = Task { [weak self] in
      try? await Task.sleep(for: delay)
      guard !Task.isCancelled, let self else { return }
      pendingScans[id] = nil
      await scan(id)
    }
  }

  /// Queues a scan behind any others and waits for it to finish.
  private func scan(_ id: UUID) async {
    let previous = lastQueuedScan
    let token = UUID()
    let task = Task { [weak self] in
      await previous?.value
      await self?.performScan(id)
    }
    lastQueuedScan = task
    queuedScans[token] = task
    await task.value
    queuedScans[token] = nil
  }

  /// Reads the configuration only now, when the scan's turn has come, so a rule changed
  /// while the scan waited behind a slow one is never run from a stale copy.
  private func performScan(_ id: UUID) async {
    guard !Task.isCancelled, !configuration.isPaused, let folder = folder(id), folder.isEnabled else { return }
    // If cancelled partway, the runner stops early and still returns what it did.
    let result = await runner.scan(folder)
    folderErrors[id] = result.errorMessage
    record(result.runs, in: folder)
    if result.hasPendingItems, pendingScans[id] == nil {
      scheduleScan(of: id, after: .seconds(5))
    }
  }

  private func record(_ runs: [RuleRun], in folder: WatchedFolder) {
    for run in runs {
      if let errorMessage = run.errorMessage {
        // A rule that fails on its first action is retried on every scan; report each distinct failure once.
        let key = "\(run.ruleID)|\(run.originalURL.path)|\(errorMessage)"
        guard reportedFailures.insert(key).inserted else { continue }
      } else if run.steps.isEmpty {
        continue
      }
      activity.insert(
        ActivityEntry(
          date: run.date,
          fileName: run.originalURL.lastPathComponent,
          folderName: folder.displayName,
          ruleName: run.ruleName,
          steps: run.steps,
          errorMessage: run.errorMessage
        ),
        at: 0
      )
      for message in run.notifications {
        postNotification(title: run.ruleName, body: message)
      }
    }
    if activity.count > Self.activityLimit {
      activity.removeLast(activity.count - Self.activityLimit)
    }
  }

  func report(_ message: String) {
    Self.logger.error("\(message, privacy: .public)")
    errorMessage = message
    isShowingError = true
  }

  private func postNotification(title: String, body: String) {
    Task {
      let center = UNUserNotificationCenter.current()
      guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return }
      let content = UNMutableNotificationContent()
      content.title = title
      content.body = body
      try? await center.add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }
  }
}
