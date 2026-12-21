import Foundation

extension Bundle {
  /// The version shown to people, such as "1.2.0".
  var shortVersion: String {
    object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
  }
}
