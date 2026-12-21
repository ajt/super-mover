import Foundation
import Testing

@testable import SuperMoverCore

/// A throwaway watched folder plus a destination, removed when the test ends.
private final class Sandbox {
  let root: URL
  let inbox: URL
  let destination: URL

  init() throws {
    root = FileManager.default.temporaryDirectory.appending(path: "SuperMoverTests-\(UUID().uuidString)")
    inbox = root.appending(path: "Inbox")
    destination = root.appending(path: "Sorted")
    try FileManager.default.createDirectory(at: inbox, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
  }

  deinit {
    try? FileManager.default.removeItem(at: root)
  }

  @discardableResult
  func addFile(_ name: String, contents: String = "x", to directory: URL? = nil) throws -> URL {
    let url = (directory ?? inbox).appending(path: name)
    try Data(contents.utf8).write(to: url)
    return url
  }

  func folder(_ rules: Rule...) -> WatchedFolder {
    WatchedFolder(path: inbox.path, rules: rules)
  }

  func exists(_ url: URL) -> Bool {
    FileManager.default.fileExists(atPath: url.path)
  }

  func names(in directory: URL) throws -> [String] {
    try FileManager.default.contentsOfDirectory(atPath: directory.path).sorted()
  }
}

private func rule(
  _ name: String = "Rule",
  mode: MatchMode = .all,
  if conditions: [Condition],
  then actions: [Action]
) -> Rule {
  Rule(name: name, isEnabled: true, matchMode: mode, conditions: conditions, actions: actions)
}

private let isPDF = Condition(attribute: .fileExtension, textOperator: .is, text: "pdf")
private let anyFile = Condition(attribute: .anyFile)
private let engine = RuleEngine(settleInterval: 0)

struct ConditionTests {
  private let evaluator = ConditionEvaluator()
  private let now = Date(timeIntervalSince1970: 1_800_000_000)

  private func matches(_ condition: Condition, _ item: FileItem) -> Bool {
    evaluator.matches(condition, item: item, now: now)
  }

  @Test
  func `text operators ignore case`() {
    let item = FileItem(url: URL(fileURLWithPath: "/tmp/Invoice March.PDF"))
    #expect(matches(Condition(attribute: .name, textOperator: .contains, text: "invoice"), item))
    #expect(matches(Condition(attribute: .name, textOperator: .startsWith, text: "INV"), item))
    #expect(matches(Condition(attribute: .name, textOperator: .endsWith, text: "march"), item))
    #expect(matches(Condition(attribute: .fileExtension, textOperator: .is, text: ".pdf"), item))
    #expect(matches(Condition(attribute: .fullName, textOperator: .is, text: "invoice march.pdf"), item))
    #expect(!matches(Condition(attribute: .name, textOperator: .doesNotContain, text: "march"), item))
    #expect(matches(Condition(attribute: .name, textOperator: .matchesRegex, text: #"^invoice \w+$"#), item))
    #expect(!matches(Condition(attribute: .name, textOperator: .matchesRegex, text: "(unclosed"), item))
  }

  @Test
  func `tag and source conditions test every value`() {
    let item = FileItem(
      url: URL(fileURLWithPath: "/tmp/a.zip"), tags: ["Work", "Urgent"],
      sourceURLs: ["https://example.com/files/a.zip"])
    #expect(matches(Condition(attribute: .tags, textOperator: .is, text: "urgent"), item))
    #expect(!matches(Condition(attribute: .tags, textOperator: .isNot, text: "urgent"), item))
    #expect(matches(Condition(attribute: .tags, textOperator: .doesNotContain, text: "home"), item))
    #expect(matches(Condition(attribute: .sourceURL, textOperator: .contains, text: "example.com"), item))
  }

  @Test
  func `size and age comparisons`() {
    let item = FileItem(
      url: URL(fileURLWithPath: "/tmp/a.mov"), size: 5_000_000,
      created: now.addingTimeInterval(-10 * 86_400))
    #expect(matches(Condition(attribute: .size, comparison: .greaterThan, amount: 4, sizeUnit: .megabytes), item))
    #expect(!matches(Condition(attribute: .size, comparison: .lessThan, amount: 4, sizeUnit: .megabytes), item))
    #expect(matches(Condition(attribute: .dateCreated, comparison: .greaterThan, amount: 1, timeUnit: .weeks), item))
    #expect(matches(Condition(attribute: .dateCreated, comparison: .lessThan, amount: 2, timeUnit: .weeks), item))
    // A missing date never matches, in either direction.
    #expect(!matches(Condition(attribute: .dateAdded, comparison: .lessThan, amount: 2, timeUnit: .weeks), item))
  }

  @Test
  func `match modes combine conditions`() {
    let item = FileItem(url: URL(fileURLWithPath: "/tmp/report.pdf"))
    let isReport = Condition(attribute: .name, textOperator: .is, text: "report")
    let isZip = Condition(attribute: .fileExtension, textOperator: .is, text: "zip")
    let actions = [Action(type: .trash)]
    #expect(evaluator.matches(rule(mode: .all, if: [isReport, isPDF], then: actions), item: item, now: now))
    #expect(!evaluator.matches(rule(mode: .all, if: [isReport, isZip], then: actions), item: item, now: now))
    #expect(evaluator.matches(rule(mode: .any, if: [isReport, isZip], then: actions), item: item, now: now))
    #expect(evaluator.matches(rule(mode: .none, if: [isZip], then: actions), item: item, now: now))
    #expect(!evaluator.matches(rule(mode: .none, if: [isZip, isPDF], then: actions), item: item, now: now))
  }

  @Test
  func `incomplete rules never match`() {
    let item = FileItem(url: URL(fileURLWithPath: "/tmp/report.pdf"))
    let blank = Condition(attribute: .name, textOperator: .contains, text: " ")
    let trash = [Action(type: .trash)]
    #expect(!evaluator.matches(rule(if: [], then: trash), item: item, now: now))
    #expect(!evaluator.matches(rule(mode: .none, if: [blank], then: trash), item: item, now: now))
    #expect(!evaluator.matches(rule(if: [anyFile], then: []), item: item, now: now))
    #expect(!evaluator.matches(rule(if: [anyFile], then: [Action(type: .move, destination: "")]), item: item, now: now))
  }

  @Test
  func `kind is read from disk`() throws {
    let sandbox = try Sandbox()
    let pdf = try FileItem(contentsOf: sandbox.addFile("a.pdf"))
    let folder = try FileItem(contentsOf: sandbox.destination)
    #expect(pdf.kind == .pdf)
    #expect(folder.kind == .folder)
    #expect(try FileItem(contentsOf: sandbox.addFile("a.jpg")).kind == .image)
    #expect(try FileItem(contentsOf: sandbox.addFile("a.zip")).kind == .archive)
    #expect(try FileItem(contentsOf: sandbox.addFile("a.dmg")).kind == .diskImage)
    #expect(try FileItem(contentsOf: sandbox.addFile("a.mp4")).kind == .movie)
    #expect(try FileItem(contentsOf: sandbox.addFile("a.mp3")).kind == .audio)
    #expect(try FileItem(contentsOf: sandbox.addFile("a.txt")).kind == .text)
    #expect(matches(Condition(attribute: .kind, textOperator: .is, kind: .pdf), pdf))
    #expect(matches(Condition(attribute: .kind, textOperator: .isNot, kind: .pdf), folder))
  }
}

struct PatternTests {
  @Test
  func `tokens expand and unknown tokens are kept`() throws {
    let created = try #require(
      Calendar.current.date(from: DateComponents(year: 2026, month: 3, day: 9)))
    let item = FileItem(url: URL(fileURLWithPath: "/tmp/scan.pdf"), kind: .pdf, created: created)
    let expander = PatternExpander()
    #expect(expander.expand("{created} {name}.{extension}", item: item, now: created) == "2026-03-09 scan.pdf")
    #expect(expander.expand("{created:yyyy}/{created:MM}", item: item, now: created) == "2026/03")
    #expect(expander.expand("{kind} {fullname} {nope}", item: item, now: created) == "PDF scan.pdf {nope}")
    // A date format cannot smuggle in a path separator.
    #expect(expander.expand("{today:yyyy/MM}", item: item, now: created) == "2026-03")
    // No date on the file: the token is left visible rather than silently dropped.
    #expect(expander.expand("{added}", item: item, now: created) == "{added}")
  }
}

struct RuleEngineTests {
  @Test
  func `moves a matching file and leaves the rest`() throws {
    let sandbox = try Sandbox()
    try sandbox.addFile("a.pdf")
    try sandbox.addFile("b.txt")
    var ledger = MatchLedger()
    let folder = sandbox.folder(
      rule(if: [isPDF], then: [Action(type: .move, destination: sandbox.destination.path)]))

    let result = engine.scan(folder, ledger: &ledger)

    #expect(result.runs.count == 1)
    #expect(result.runs.first?.errorMessage == nil)
    #expect(try sandbox.names(in: sandbox.inbox) == ["b.txt"])
    #expect(try sandbox.names(in: sandbox.destination) == ["a.pdf"])
  }

  @Test
  func `disabled rules do nothing`() throws {
    let sandbox = try Sandbox()
    try sandbox.addFile("a.pdf")
    var ledger = MatchLedger()
    var disabled = rule(if: [anyFile], then: [Action(type: .trash)])
    disabled.isEnabled = false

    #expect(engine.scan(sandbox.folder(disabled), ledger: &ledger).runs.isEmpty)
    #expect(try sandbox.names(in: sandbox.inbox) == ["a.pdf"])
  }

  @Test
  func `collision policies`() throws {
    let sandbox = try Sandbox()
    for (policy, expected) in [
      (CollisionPolicy.rename, ["a 2.pdf", "a.pdf"]), (.skip, ["a.pdf"]), (.replace, ["a.pdf"]),
    ] {
      let source = try sandbox.addFile("a.pdf", contents: "new")
      let existing = try sandbox.addFile("a.pdf", contents: "old", to: sandbox.destination)
      var ledger = MatchLedger()
      let folder = sandbox.folder(
        rule(if: [isPDF], then: [Action(type: .move, destination: sandbox.destination.path, collision: policy)]))

      let result = engine.scan(folder, ledger: &ledger)

      #expect(result.runs.first?.errorMessage == nil)
      #expect(try sandbox.names(in: sandbox.destination) == expected)
      let survivor = try String(contentsOf: existing, encoding: .utf8)
      #expect(survivor == (policy == .replace ? "new" : "old"))
      #expect(sandbox.exists(source) == (policy == .skip))
      for name in try sandbox.names(in: sandbox.destination) + sandbox.names(in: sandbox.inbox) {
        try? FileManager.default.removeItem(at: sandbox.destination.appending(path: name))
        try? FileManager.default.removeItem(at: sandbox.inbox.appending(path: name))
      }
    }
  }

  @Test
  func `sorts into a dated subfolder`() throws {
    let sandbox = try Sandbox()
    try sandbox.addFile("a.pdf")
    var ledger = MatchLedger()
    let folder = sandbox.folder(
      rule(if: [isPDF], then: [Action(type: .sortIntoSubfolder, pattern: "PDFs/{today:yyyy}")]))
    let now = Date.now

    let result = engine.scan(folder, ledger: &ledger, now: now.addingTimeInterval(1))

    let year = Calendar.current.component(.year, from: now)
    #expect(result.runs.first?.errorMessage == nil)
    #expect(sandbox.exists(sandbox.inbox.appending(path: "PDFs/\(year)/a.pdf")))
  }

  @Test
  func `subfolder patterns cannot escape the watched folder`() throws {
    let sandbox = try Sandbox()
    let file = try sandbox.addFile("a.pdf")
    var ledger = MatchLedger()
    let folder = sandbox.folder(
      rule(if: [isPDF], then: [Action(type: .sortIntoSubfolder, pattern: "../Elsewhere")]))

    let result = engine.scan(folder, ledger: &ledger)

    #expect(result.runs.first?.errorMessage != nil)
    #expect(sandbox.exists(file))
    #expect(!sandbox.exists(sandbox.root.appending(path: "Elsewhere")))
  }

  @Test
  func `a rename is applied once, not on every scan`() throws {
    let sandbox = try Sandbox()
    try sandbox.addFile("a.pdf")
    var ledger = MatchLedger()
    let folder = sandbox.folder(
      rule(if: [isPDF], then: [Action(type: .rename, pattern: "x-{name}.{extension}")]))

    #expect(engine.scan(folder, ledger: &ledger).runs.count == 1)
    #expect(engine.scan(folder, ledger: &ledger).runs.isEmpty)
    #expect(try sandbox.names(in: sandbox.inbox) == ["x-a.pdf"])
  }

  @Test
  func `a rule runs again after it is edited`() throws {
    let sandbox = try Sandbox()
    try sandbox.addFile("a.pdf")
    var ledger = MatchLedger()
    var tagging = rule(if: [isPDF], then: [Action(type: .addTags, pattern: "One")])

    #expect(engine.scan(sandbox.folder(tagging), ledger: &ledger).runs.count == 1)
    tagging.name = "Renamed only"
    #expect(engine.scan(sandbox.folder(tagging), ledger: &ledger).runs.isEmpty)
    tagging.actions[0].pattern = "One, Two"
    #expect(engine.scan(sandbox.folder(tagging), ledger: &ledger).runs.count == 1)

    let item = try FileItem(contentsOf: sandbox.inbox.appending(path: "a.pdf"))
    #expect(item.tags == ["One", "Two"])
  }

  @Test
  func `only the first matching rule runs unless it continues`() throws {
    let sandbox = try Sandbox()
    try sandbox.addFile("a.pdf")
    let first = rule("First", if: [isPDF], then: [Action(type: .addTags, pattern: "First")])
    let second = rule("Second", if: [anyFile], then: [Action(type: .addTags, pattern: "Second")])
    var ledger = MatchLedger()

    #expect(engine.scan(sandbox.folder(first, second), ledger: &ledger).runs.map(\.ruleName) == ["First"])
    // The first rule still matches on later scans, so it keeps shadowing the second.
    #expect(engine.scan(sandbox.folder(first, second), ledger: &ledger).runs.isEmpty)

    var continuing = first
    continuing.actions.append(Action(type: .continueMatching))
    let runs = engine.scan(sandbox.folder(continuing, second), ledger: &ledger).runs
    #expect(runs.map(\.ruleName) == ["First", "Second"])
  }

  @Test
  func `an ignore rule shields files from later rules`() throws {
    let sandbox = try Sandbox()
    try sandbox.addFile("keep.pdf")
    try sandbox.addFile("junk.pdf")
    var ledger = MatchLedger()
    let folder = sandbox.folder(
      rule(if: [Condition(attribute: .name, textOperator: .is, text: "keep")], then: [Action(type: .ignore)]),
      rule(if: [anyFile], then: [Action(type: .move, destination: sandbox.destination.path)]))

    _ = engine.scan(folder, ledger: &ledger)

    #expect(try sandbox.names(in: sandbox.inbox) == ["keep.pdf"])
  }

  @Test
  func `a failed action stops the rule and is retried`() throws {
    let sandbox = try Sandbox()
    let file = try sandbox.addFile("a.pdf")
    var ledger = MatchLedger()
    let folder = sandbox.folder(
      rule(
        if: [isPDF],
        then: [
          Action(type: .runShellScript, pattern: "echo boom >&2; exit 3"),
          Action(type: .trash),
        ]))

    let first = engine.scan(folder, ledger: &ledger)
    let second = engine.scan(folder, ledger: &ledger)

    #expect(first.runs.first?.errorMessage?.contains("status 3") == true)
    #expect(first.runs.first?.errorMessage?.contains("boom") == true)
    #expect(second.runs.count == 1)
    #expect(sandbox.exists(file))
  }

  @Test
  func `a script receives the file path`() throws {
    let sandbox = try Sandbox()
    try sandbox.addFile("a.pdf")
    var ledger = MatchLedger()
    let marker = sandbox.root.appending(path: "marker.txt")
    let script = "print -r -- \"$1|$SUPER_MOVER_FILE\" > '\(marker.path)'"
    let folder = sandbox.folder(rule(if: [isPDF], then: [Action(type: .runShellScript, pattern: script)]))

    let result = engine.scan(folder, ledger: &ledger)

    #expect(result.runs.first?.errorMessage == nil)
    // The temporary directory is reached through a symlink (/var -> /private/var),
    // so compare the two values to each other and check only the tail of the path.
    let output = try String(contentsOf: marker, encoding: .utf8)
    let values = output.dropLast().split(separator: "|")
    #expect(values.count == 2)
    #expect(values.first == values.last)
    #expect(values.first?.hasSuffix("/Inbox/a.pdf") == true)
  }

  @Test
  func `tokens are never expanded into a script`() throws {
    let sandbox = try Sandbox()
    // A file name that would run a command if it were pasted into the script text.
    try sandbox.addFile("$(touch INJECTED).pdf")
    var ledger = MatchLedger()
    let marker = sandbox.root.appending(path: "marker.txt")
    // Quoted, because zsh reads a bare `{name} >` as a file-descriptor redirection.
    let script = "print -r -- \"{name}\" > '\(marker.path)'"
    let folder = sandbox.folder(rule(if: [isPDF], then: [Action(type: .runShellScript, pattern: script)]))

    let result = engine.scan(folder, ledger: &ledger)

    #expect(result.runs.first?.errorMessage == nil)
    let output = try String(contentsOf: marker, encoding: .utf8)
    #expect(output == "{name}\n")
    #expect(try sandbox.names(in: sandbox.inbox) == ["$(touch INJECTED).pdf"])
  }

  @Test
  func `a regex that does not compile disables the rule`() throws {
    let sandbox = try Sandbox()
    try sandbox.addFile("a.pdf")
    var ledger = MatchLedger()
    let broken = Condition(attribute: .name, textOperator: .matchesRegex, text: "(unclosed")
    // "None of" must not turn the broken condition's failure into a match for every file.
    let folder = sandbox.folder(rule(mode: .none, if: [broken], then: [Action(type: .trash)]))

    #expect(!broken.isComplete)
    #expect(engine.scan(folder, ledger: &ledger).runs.isEmpty)
    #expect(try sandbox.names(in: sandbox.inbox) == ["a.pdf"])
  }

  @Test(arguments: CollisionPolicy.allCases)
  func `copying into the watched folder itself is refused`(policy: CollisionPolicy) throws {
    let sandbox = try Sandbox()
    try sandbox.addFile("a.pdf", contents: "original")
    var ledger = MatchLedger()
    let folder = sandbox.folder(
      rule(if: [isPDF], then: [Action(type: .copy, destination: sandbox.inbox.path, collision: policy)]))

    // A copy would match the rule again, so repeated scans must not pile up files.
    let first = engine.scan(folder, ledger: &ledger)
    _ = engine.scan(folder, ledger: &ledger)

    #expect(first.runs.first?.errorMessage != nil)
    #expect(try sandbox.names(in: sandbox.inbox) == ["a.pdf"])
    let original = try String(contentsOf: sandbox.inbox.appending(path: "a.pdf"), encoding: .utf8)
    #expect(original == "original")
  }

  @Test
  func `an extension regex is used exactly as written`() throws {
    let sandbox = try Sandbox()
    try sandbox.addFile("a.pdf")
    try sandbox.addFile("README")
    var ledger = MatchLedger()
    // "Trash anything without an extension": files that have one must be left alone.
    let hasExtension = Condition(attribute: .fileExtension, textOperator: .matchesRegex, text: ".+")
    let folder = sandbox.folder(rule(mode: .none, if: [hasExtension], then: [Action(type: .trash)]))

    _ = engine.scan(folder, ledger: &ledger)

    #expect(try sandbox.names(in: sandbox.inbox) == ["a.pdf"])
  }

  @Test
  func `a rule that failed partway keeps later rules away from the file`() throws {
    let sandbox = try Sandbox()
    try sandbox.addFile("a.pdf")
    var ledger = MatchLedger()
    let backup = rule(
      "Back up",
      if: [isPDF],
      then: [
        Action(type: .addTags, pattern: "Seen"),
        Action(type: .runShellScript, pattern: "exit 1"),
        Action(type: .continueMatching),
      ])
    let folder = sandbox.folder(backup, rule("Trash", if: [anyFile], then: [Action(type: .trash)]))

    _ = engine.scan(folder, ledger: &ledger)
    let second = engine.scan(folder, ledger: &ledger)

    #expect(second.runs.isEmpty)
    #expect(try sandbox.names(in: sandbox.inbox) == ["a.pdf"])
  }

  @Test
  func `a preview follows a rename that changes the kind`() throws {
    let sandbox = try Sandbox()
    try sandbox.addFile("a.txt")
    var ledger = MatchLedger()
    let folder = sandbox.folder(
      rule(
        "Rename", if: [Condition(attribute: .fileExtension, textOperator: .is, text: "txt")],
        then: [Action(type: .rename, pattern: "{name}.pdf"), Action(type: .continueMatching)]),
      rule("Trash PDFs", if: [Condition(attribute: .kind, textOperator: .is, kind: .pdf)], then: [Action(type: .trash)]))

    let preview = RuleEngine(isDryRun: true, settleInterval: 0).scan(folder, ledger: &ledger)
    let live = engine.scan(folder, ledger: &ledger)

    #expect(preview.runs.map(\.ruleName) == ["Rename", "Trash PDFs"])
    #expect(live.runs.map(\.ruleName) == preview.runs.map(\.ruleName))
  }

  @Test
  func `a subfolder that is a symlink out of the watched folder is refused`() throws {
    let sandbox = try Sandbox()
    let file = try sandbox.addFile("a.pdf")
    let outside = sandbox.root.appending(path: "Elsewhere")
    try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
    try sandbox.addFile("a.pdf", contents: "precious", to: outside)
    try FileManager.default.createSymbolicLink(at: sandbox.inbox.appending(path: "Archive"), withDestinationURL: outside)
    var ledger = MatchLedger()
    let folder = sandbox.folder(
      rule(if: [isPDF], then: [Action(type: .sortIntoSubfolder, pattern: "Archive/2026", collision: .replace)]))

    let result = engine.scan(folder, ledger: &ledger)

    #expect(result.runs.contains { $0.errorMessage != nil })
    #expect(sandbox.exists(file))
    #expect(try sandbox.names(in: outside) == ["a.pdf"])
    let untouched = try String(contentsOf: outside.appending(path: "a.pdf"), encoding: .utf8)
    #expect(untouched == "precious")
  }

  @Test
  func `a rule that fails partway is not repeated on every scan`() throws {
    let sandbox = try Sandbox()
    try sandbox.addFile("a.pdf")
    var ledger = MatchLedger()
    let folder = sandbox.folder(
      rule(
        if: [isPDF],
        then: [
          Action(type: .copy, destination: sandbox.destination.path),
          Action(type: .runShellScript, pattern: "exit 1"),
        ]))

    let first = engine.scan(folder, ledger: &ledger)
    let second = engine.scan(folder, ledger: &ledger)

    #expect(first.runs.first?.errorMessage?.contains("will not try this file again") == true)
    #expect(second.runs.isEmpty)
    // Without the guard, every scan would add another copy.
    #expect(try sandbox.names(in: sandbox.destination) == ["a.pdf"])
  }

  @Test
  func `a preview sees what earlier rules would have changed`() throws {
    let sandbox = try Sandbox()
    try sandbox.addFile("a.pdf")
    var ledger = MatchLedger()
    let folder = sandbox.folder(
      rule("Tag", if: [isPDF], then: [Action(type: .addTags, pattern: "Doomed"), Action(type: .continueMatching)]),
      rule(
        "Trash tagged", if: [Condition(attribute: .tags, textOperator: .is, text: "Doomed")],
        then: [Action(type: .trash)]))

    let preview = RuleEngine(isDryRun: true, settleInterval: 0).scan(folder, ledger: &ledger)
    #expect(preview.runs.map(\.ruleName) == ["Tag", "Trash tagged"])
    #expect(try sandbox.names(in: sandbox.inbox) == ["a.pdf"])

    let live = engine.scan(folder, ledger: &ledger)
    #expect(live.runs.map(\.ruleName) == preview.runs.map(\.ruleName))
    #expect(try sandbox.names(in: sandbox.inbox).isEmpty)
  }

  @Test
  func `history is kept for live rules and dropped for deleted ones`() throws {
    let sandbox = try Sandbox()
    try sandbox.addFile("a.pdf")
    let tagging = rule(if: [isPDF], then: [Action(type: .addTags, pattern: "One")])
    var ledger = MatchLedger()
    _ = engine.scan(sandbox.folder(tagging), ledger: &ledger)

    ledger.forgetRules(except: [tagging.id])
    #expect(engine.scan(sandbox.folder(tagging), ledger: &ledger).runs.isEmpty)

    ledger.forgetRules(except: [])
    #expect(ledger.count == 0)
  }

  @Test
  func `a dry run reports the plan and touches nothing`() throws {
    let sandbox = try Sandbox()
    try sandbox.addFile("a.pdf")
    var ledger = MatchLedger()
    let folder = sandbox.folder(
      rule(
        if: [isPDF],
        then: [
          Action(type: .rename, pattern: "renamed.pdf"),
          Action(type: .addTags, pattern: "Filed"),
          Action(type: .move, destination: sandbox.root.appending(path: "NotCreated").path),
          Action(type: .trash),
        ]))

    let result = RuleEngine(isDryRun: true, settleInterval: 0).scan(folder, ledger: &ledger)

    let steps = try #require(result.runs.first?.steps)
    #expect(steps.count == 4)
    #expect(steps[0] == "Rename to renamed.pdf")
    #expect(steps[2].hasSuffix("NotCreated/renamed.pdf"))
    #expect(try sandbox.names(in: sandbox.root) == ["Inbox", "Sorted"])
    #expect(try sandbox.names(in: sandbox.inbox) == ["a.pdf"])
    #expect(try FileItem(contentsOf: sandbox.inbox.appending(path: "a.pdf")).tags.isEmpty)
    // The dry run recorded nothing, so the real run still happens.
    #expect(engine.scan(folder, ledger: &ledger).runs.count == 1)
  }

  @Test
  func `files still being written wait for a later scan`() throws {
    let sandbox = try Sandbox()
    try sandbox.addFile("fresh.pdf")
    try sandbox.addFile("movie.mp4.crdownload")
    var ledger = MatchLedger()
    let folder = sandbox.folder(rule(if: [anyFile], then: [Action(type: .trash)]))

    let early = RuleEngine(settleInterval: 3).scan(folder, ledger: &ledger)
    #expect(early.runs.isEmpty)
    #expect(early.hasPendingItems)

    let later = RuleEngine(settleInterval: 3).scan(folder, ledger: &ledger, now: .now.addingTimeInterval(10))
    #expect(later.runs.count == 1)
    #expect(later.hasPendingItems)
    #expect(try sandbox.names(in: sandbox.inbox) == ["movie.mp4.crdownload"])
  }

  @Test
  func `an unreadable folder reports an error`() {
    var ledger = MatchLedger()
    let folder = WatchedFolder(path: "/nonexistent/\(UUID().uuidString)", rules: [])
    #expect(engine.scan(folder, ledger: &ledger).errorMessage != nil)
  }

  @Test
  func `the ledger survives a save and load`() throws {
    let sandbox = try Sandbox()
    try sandbox.addFile("a.pdf")
    let tagging = rule(if: [isPDF], then: [Action(type: .addTags, pattern: "One")])
    var ledger = MatchLedger()
    _ = engine.scan(sandbox.folder(tagging), ledger: &ledger)

    let store = JSONFileStore<MatchLedger>(url: sandbox.root.appending(path: "state/ledger.json"))
    try store.save(ledger)
    var reloaded = try #require(try store.load())

    #expect(engine.scan(sandbox.folder(tagging), ledger: &reloaded).runs.isEmpty)
  }
}
