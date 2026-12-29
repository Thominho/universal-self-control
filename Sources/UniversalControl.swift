// "Other Mac only" flips the same per-user preference as System Settings and restarts the
// Universal Control agent so that it notices.
import Foundation

enum UniversalControl {
  private static let domain = "com.apple.universalcontrol" as CFString
  static var isDisabled: Bool {
    (CFPreferencesCopyValue("Disable" as CFString, domain, kCFPreferencesCurrentUser, kCFPreferencesCurrentHost) as? NSNumber)?.boolValue ?? false
  }
  static func set(disabled: Bool) {
    // Only undo what this app did. Someone may have turned Universal Control off on purpose.
    guard isDisabled != disabled, disabled || UserDefaults.standard.bool(forKey: "disabledUniversalControl") else { return }
    UserDefaults.standard.set(disabled, forKey: "disabledUniversalControl")
    CFPreferencesSetValue("Disable" as CFString, disabled ? kCFBooleanTrue : nil, domain, kCFPreferencesCurrentUser, kCFPreferencesCurrentHost)
    CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesCurrentHost)
    let job = "gui/\(getuid())/com.apple.ensemble"
    if run("/bin/launchctl", ["kickstart", "-k", job]) != 0 {
      run("/usr/bin/pkill", ["-x", "UniversalControl"]); run("/bin/launchctl", ["kickstart", job])
    }
    log.notice("Universal Control disabled: \(disabled, privacy: .public)")
  }
}

@discardableResult func run(_ path: String, _ arguments: [String]) -> Int32 {
  let p = Process(); p.executableURL = URL(fileURLWithPath: path); p.arguments = arguments
  p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
  do { try p.run() } catch { return -1 }
  p.waitUntilExit(); return p.terminationStatus
}
