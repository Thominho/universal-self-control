// Universal Self-Control: keeps the keyboard and mouse shared through Universal Control on one Mac.
import Cocoa
import ServiceManagement
import os

let bundleID = "io.github.thominho.universal-self-control"
let log = Logger(subsystem: bundleID, category: "main")

switch CommandLine.arguments.dropFirst().first {
case "--selftest": selfTest()
case "--trusted": exit(AXIsProcessTrusted() ? 0 : 1)
case "--open-at-login":   // the menu item, for scripts
  do { try SMAppService.mainApp.register(); exit(0) } catch { print(error.localizedDescription); exit(1) }
case "--clean-up": try? SMAppService.mainApp.unregister(); CtrlCmd.undo(); exit(0)   // used by uninstall.sh
case "--update":   // the menu item, for scripts. The running app has to be restarted by hand
  Task { do { print(try await Updater.install().map { "updated to \($0)" } ?? "\(Updater.version) is the latest"); exit(0) } catch { print("not updated: \(error)"); exit(1) } }
  dispatchMain()
case "--would-install":   // PATH VERSION: would this copy accept that app as an update?
  let a = CommandLine.arguments; guard a.count == 4 else { exit(2) }
  do { try Updater.check(URL(fileURLWithPath: a[2]), is: a[3]); print("yes"); exit(0) } catch { print("no: \(error)"); exit(1) }
case "--built-in-helper": BuiltInHelper.main()
default:
  let app = NSApplication.shared, delegate = App()
  app.delegate = delegate; app.setActivationPolicy(.accessory)
  withExtendedLifetime(delegate) { app.run() }
}
