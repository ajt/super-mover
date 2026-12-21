import Foundation

/// Reports when items are added to, removed from, or renamed in one folder.
@MainActor
final class FolderMonitor {
  private let source: DispatchSourceFileSystemObject

  /// Returns nil when the folder cannot be opened (missing, or no permission).
  init?(url: URL, didChange: @escaping @MainActor () -> Void) {
    let descriptor = open(url.path, O_EVTONLY)
    guard descriptor >= 0 else { return nil }
    source = DispatchSource.makeFileSystemObjectSource(
      fileDescriptor: descriptor, eventMask: [.write, .rename, .delete], queue: .main)
    source.setEventHandler {
      MainActor.assumeIsolated { didChange() }
    }
    source.setCancelHandler {
      close(descriptor)
    }
    source.resume()
  }

  func stop() {
    source.cancel()
  }
}
