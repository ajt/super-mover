import SuperMoverCore
import SwiftUI

struct ActionRow: View {
  @Binding var action: Action
  let didRemove: () -> Void

  @State private var isChoosingFolder = false

  var body: some View {
    VStack(alignment: .leading, spacing: Metrics.spacing) {
      HStack(alignment: .firstTextBaseline, spacing: Metrics.spacing) {
        Picker("Action", selection: $action.type) {
          ForEach(ActionType.allCases, id: \.self) { type in
            Text(type.title).tag(type)
          }
        }
        .frame(width: Metrics.actionPickerWidth)

        if action.type.usesDestination {
          TextField("Folder", text: $action.destination, prompt: Text(action.type.prompt))
            .textFieldStyle(.roundedBorder)
          Button("Choose…", action: chooseFolder)
        } else if action.type == .runShellScript {
          TextField("Script", text: $action.pattern, prompt: Text(action.type.prompt), axis: .vertical)
            .textFieldStyle(.roundedBorder)
            .font(.body.monospaced())
            .lineLimit(1...6)
        } else if action.type.usesPattern {
          TextField("Value", text: $action.pattern, prompt: Text(action.type.prompt))
            .textFieldStyle(.roundedBorder)
        } else {
          Text(action.type.prompt)
            .foregroundStyle(.secondary)
          Spacer()
        }

        Button("Remove Action", systemImage: "minus.circle", action: didRemove)
          .buttonStyle(.borderless)
          .labelStyle(.iconOnly)
      }

      if action.type.usesCollisionPolicy {
        HStack(spacing: Metrics.spacing) {
          Text("If the name is already taken:")
            .foregroundStyle(.secondary)
          Picker("If the name is already taken", selection: $action.collision) {
            ForEach(CollisionPolicy.allCases, id: \.self) { policy in
              Text(policy.title).tag(policy)
            }
          }
          .fixedSize()
        }
        // Lines up under the field, past the action picker.
        .padding(.leading, Metrics.actionPickerWidth + Metrics.spacing)
      }
    }
    .labelsHidden()
    .fileImporter(isPresented: $isChoosingFolder, allowedContentTypes: [.folder], onCompletion: didChooseFolder)
  }

  private func chooseFolder() {
    isChoosingFolder = true
  }

  private func didChooseFolder(_ result: Result<URL, any Error>) {
    guard case .success(let url) = result else { return }
    action.destination = (url.path as NSString).abbreviatingWithTildeInPath
  }
}
