import SwiftUI

struct NoRulesView: View {
  @Environment(WindowState.self) private var windowState
  let folderName: String

  var body: some View {
    ContentUnavailableView {
      Label("No Rules", systemImage: "list.bullet.rectangle")
    } description: {
      Text("A rule says which files to look for in “\(folderName)” and what to do with them.")
    } actions: {
      Button("New Rule", action: windowState.addRule)
        .buttonStyle(.borderedProminent)
      Text("or press ⌘N")
        .font(.callout)
        .foregroundStyle(.secondary)
    }
  }
}
