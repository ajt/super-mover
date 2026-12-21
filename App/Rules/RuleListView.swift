import SuperMoverCore
import SwiftUI

/// The detail column: one folder's rules, with its toolbar, sheets, and dialogs.
struct RuleListView: View {
  @Environment(WindowState.self) private var windowState
  @Environment(\.openWindow) private var openWindow
  @Binding var folder: WatchedFolder

  var body: some View {
    @Bindable var windowState = windowState
    VStack(spacing: 0) {
      StatusBanners(folder: folder)
      if folder.rules.isEmpty {
        NoRulesView(folderName: folder.displayName)
      } else {
        RuleList(folder: $folder)
      }
    }
    .navigationTitle(folder.displayName)
    .navigationSubtitle((folder.path as NSString).abbreviatingWithTildeInPath)
    .searchable(text: $windowState.searchText, prompt: "Search Rules")
    .toolbar {
      ToolbarItemGroup {
        Button("New Rule", systemImage: "plus", action: windowState.addRule)
          .help("New rule (⌘N)")
        Button("Preview", systemImage: "eye", action: windowState.preview)
          .help("Show what the enabled rules would do right now, without doing it (⇧⌘P)")
          .disabled(!folder.rules.contains(where: \.isEnabled))
        Button("Activity", systemImage: "clock.arrow.circlepath", action: openActivity)
          .help("Show what the rules have done (⇧⌘0)")
      }
    }
    .sheet(item: $windowState.editedRule) { rule in
      RuleEditor(folder: folder, original: rule)
    }
    .sheet(isPresented: $windowState.isPreviewing) {
      PreviewSheet(title: "Preview of “\(folder.displayName)”", folder: folder)
    }
    .confirmationDialog("Delete this rule?", item: $windowState.rulePendingDeletion) { rule in
      Button("Delete “\(rule.name)”", role: .destructive) {
        delete(rule)
      }
    } message: { _ in
      Text("This cannot be undone. Files the rule already handled stay where they are.")
    }
  }

  private func openActivity() {
    openWindow(id: WindowID.activity)
  }

  private func delete(_ rule: Rule) {
    folder.rules.removeAll { $0.id == rule.id }
  }
}
