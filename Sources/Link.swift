// The shared mouse travels over a direct Wi-Fi link between the two Macs, even when both are on a cable.
// After sleep macOS sometimes brings that link up in a mode with a hole in it twice a second, and the
// mouse stutters. Turning Wi-Fi off and on makes macOS set the link up again.
import CoreWLAN
import Foundation

enum Link {
  private(set) static var isRestarting = false
  private static var wifi: CWInterface? { CWWiFiClient.shared().interface() }
  /// Wi-Fi that is off was turned off by someone, and this must not turn it on.
  static var canRestart: Bool { wifi?.powerOn() == true }

  /// One separate process does both, so that Wi-Fi comes back even if this app quits in between.
  /// networksetup reports success even when it fails, so what counts is whether Wi-Fi really went off.
  static func turnOffAndOn(_ device: String, tool: String = "/usr/sbin/networksetup", pause: Int = 3) -> Bool {
    let script = #"""
      "$1" -setairportpower "$2" off; state="$("$1" -getairportpower "$2")"
      sleep "$3"; "$1" -setairportpower "$2" on
      case "$state" in *": Off") exit 0 ;; *) exit 1 ;; esac
      """#
    return run("/bin/sh", ["-c", script, "sh", tool, device, String(pause)]) == 0
  }

  static func restart(_ done: @escaping (Bool) -> Void) {
    guard !isRestarting, canRestart, let device = wifi?.interfaceName else { return }
    isRestarting = true; log.notice("restarting Wi-Fi")
    DispatchQueue.global().async {
      let ok = turnOffAndOn(device)
      if !canRestart { try? wifi?.setPower(true) }
      DispatchQueue.main.async { isRestarting = false; log.notice("Wi-Fi restarted: \(ok, privacy: .public)"); done(ok) }
    }
  }
}
