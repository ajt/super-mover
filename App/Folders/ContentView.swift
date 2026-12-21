import SuperMoverCore
import SwiftUI

/// The main window: watched folders on the left, the selected folder's rules on the right.
struct ContentView: View {
  @Environment(AppModel.self) private var model
  @Environment(WindowState.self) private var windowState

  var body: some View {
    @Bindable var model = model
    @Bindable var windowState = windowState
    NavigationSplitView {
      FolderSidebar()
        .navigationSplitViewColumnWidth(
          min: Metrics.sidebarMinWidth, ideal: Metrics.sidebarIdealWidth, max: Metrics.sidebarMaxWidth)
    } detail: {
      if let folder = model.folder(windowState.selectedFolderID) {
        RuleListView(folder: $model[folder: folder.id, default: folder])
      } else {
        NoFolderView()
      }
    }
    .fileImporter(
      isPresented: $windowState.isAddingFolder, allowedContentTypes: [.folder], onCompletion: didPickFolder
    )
    .onChange(of: model.configuration.folders.map(\.id), initial: true, selectFallbackFolder)
    .alert("Something Went Wrong", isPresented: $model.isShowingError) {
    } message: {
      Text(model.errorMessage ?? "")
    }
  }

  private func didPickFolder(_ result: Result<URL, any Error>) {
    guard case .success(let url) = result else { return }
    windowState.selectedFolderID = model.addFolder(at: url)
  }

  /// Saved folders load just after the window appears, and removal can orphan the selection.
  private func selectFallbackFolder(_: [UUID], _ ids: [UUID]) {
    guard !ids.contains(where: { $0 == windowState.selectedFolderID }) else { return }
    windowState.selectedFolderID = ids.first
  }
}
