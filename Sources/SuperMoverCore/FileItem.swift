import Foundation
import UniformTypeIdentifiers

/// A snapshot of the metadata rules can test.
public struct FileItem: Sendable {
  public var url: URL
  /// Inode number; identifies the file across renames and moves on one volume.
  public var fileID: UInt64
  public var isDirectory: Bool
  public var kind: FileKind
  public var size: Int64
  public var created: Date?
  public var modified: Date?
  public var added: Date?
  public var lastOpened: Date?
  public var tags: [String]
  public var sourceURLs: [String]

  public init(
    url: URL,
    fileID: UInt64 = 0,
    isDirectory: Bool = false,
    kind: FileKind = .other,
    size: Int64 = 0,
    created: Date? = nil,
    modified: Date? = nil,
    added: Date? = nil,
    lastOpened: Date? = nil,
    tags: [String] = [],
    sourceURLs: [String] = []
  ) {
    self.url = url
    self.fileID = fileID
    self.isDirectory = isDirectory
    self.kind = kind
    self.size = size
    self.created = created
    self.modified = modified
    self.added = added
    self.lastOpened = lastOpened
    self.tags = tags
    self.sourceURLs = sourceURLs
  }

  public var fullName: String { url.lastPathComponent }
  public var name: String { url.deletingPathExtension().lastPathComponent }
  public var fileExtension: String { url.pathExtension }
}

extension FileItem {
  private static let resourceKeys: Set<URLResourceKey> = [
    .isDirectoryKey, .isPackageKey, .fileSizeKey, .creationDateKey, .contentModificationDateKey,
    .addedToDirectoryDateKey, .contentAccessDateKey, .tagNamesKey, .contentTypeKey,
  ]

  /// Reads the item's metadata from disk.
  public init(contentsOf url: URL) throws {
    // A fresh URL value avoids stale cached resource values.
    let url = URL(fileURLWithPath: url.path)
    let values = try url.resourceValues(forKeys: Self.resourceKeys)
    let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
    let isDirectory = values.isDirectory ?? false
    self.init(
      url: url,
      fileID: (attributes[.systemFileNumber] as? NSNumber)?.uint64Value ?? 0,
      isDirectory: isDirectory,
      kind: Self.kind(
        for: values.contentType, isDirectory: isDirectory, isPackage: values.isPackage ?? false),
      size: Int64(values.fileSize ?? 0),
      created: values.creationDate,
      modified: values.contentModificationDate,
      added: values.addedToDirectoryDate,
      lastOpened: values.contentAccessDate,
      tags: values.tagNames ?? [],
      sourceURLs: Self.sourceURLs(atPath: url.path)
    )
  }

  static func kind(for type: UTType?, isDirectory: Bool, isPackage: Bool) -> FileKind {
    if let type {
      if type.conforms(to: .application) { return .application }
      if isDirectory, !isPackage { return .folder }
      if type.conforms(to: .pdf) { return .pdf }
      if type.conforms(to: .image) { return .image }
      if type.conforms(to: .audiovisualContent), !type.conforms(to: .audio) { return .movie }
      if type.conforms(to: .audio) { return .audio }
      if type.conforms(to: .diskImage) { return .diskImage }
      if type.conforms(to: .archive) { return .archive }
      if type.conforms(to: .compositeContent) || type.conforms(to: .spreadsheet)
        || type.conforms(to: .presentation)
      {
        return .document
      }
      if type.conforms(to: .text) { return .text }
    }
    return if isDirectory, !isPackage { .folder } else { .other }
  }

  /// Where the file was downloaded from, as recorded by Safari, Mail, and others.
  static func sourceURLs(atPath path: String) -> [String] {
    let attribute = "com.apple.metadata:kMDItemWhereFroms"
    let length = getxattr(path, attribute, nil, 0, 0, 0)
    guard length > 0 else { return [] }
    var data = Data(count: length)
    let readLength = data.withUnsafeMutableBytes {
      getxattr(path, attribute, $0.baseAddress, length, 0, 0)
    }
    guard readLength > 0,
      let list = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String]
    else { return [] }
    return list
  }
}
