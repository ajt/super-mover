import Foundation

/// One line of the activity log: what a rule did to a file.
struct ActivityEntry: Identifiable {
  let id = UUID()
  var date: Date
  var fileName: String
  var folderName: String
  var ruleName: String
  var steps: [String]
  var errorMessage: String?
}
