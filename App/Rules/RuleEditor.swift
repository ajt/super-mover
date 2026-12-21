import SuperMoverCore
import SwiftUI

/// Edits a copy of a rule; nothing reaches the live rules until Save.
struct RuleEditor: View {
  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  let folder: WatchedFolder

  @State private var draft: Rule
  @State private var isPreviewing = false

  init(folder: WatchedFolder, original: Rule) {
    self.folder = folder
    _draft = State(initialValue: original)
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      ScrollView {
        VStack(alignment: .leading, spacing: Metrics.sectionSpacing) {
          TextField("Rule name", text: $draft.name)
            .textFieldStyle(.roundedBorder)
          ConditionsEditor(rule: $draft)
          ActionsEditor(rule: $draft)
          Text(PatternExpander.tokenHelp)
            .font(.callout)
            .foregroundStyle(.secondary)
        }
        .padding(Metrics.contentPadding)
      }

      Divider()
      HStack {
        Button("Preview…", action: preview)
          .disabled(!draft.isComplete)
          .help("Show what this rule would do to the files in the folder right now")
        if !draft.isComplete {
          Text("Fill in every field to preview or run this rule.")
            .font(.callout)
            .foregroundStyle(.secondary)
        }
        Spacer()
        Button("Cancel", role: .cancel, action: cancel)
          .keyboardShortcut(.cancelAction)
        Button("Save", action: save)
          .keyboardShortcut(.defaultAction)
      }
      .padding(Metrics.sectionSpacing)
    }
    .frame(
      minWidth: Metrics.editorMinSize.width, idealWidth: Metrics.editorMinSize.width,
      minHeight: Metrics.editorMinSize.height, idealHeight: Metrics.editorMinSize.height
    )
    .sheet(isPresented: $isPreviewing) {
      PreviewSheet(title: "Preview of “\(draft.name)”", folder: previewFolder)
    }
  }

  /// The folder with only this draft, enabled, so the preview shows this rule alone.
  private var previewFolder: WatchedFolder {
    var rule = draft
    rule.isEnabled = true
    var folder = folder
    folder.rules = [rule]
    return folder
  }

  private func preview() {
    isPreviewing = true
  }

  private func cancel() {
    dismiss()
  }

  private func save() {
    model.saveRule(draft, in: folder.id)
    dismiss()
  }
}
