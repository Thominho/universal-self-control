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
case "--forget-login": try? SMAppService.mainApp.unregister(); exit(0)   // used by uninstall.sh
case "--built-in-helper": BuiltInHelper.main()
default:
  let app = NSApplication.shared, delegate = App()
  app.delegate = delegate; app.setActivationPolicy(.accessory)
  withExtendedLifetime(delegate) { app.run() }
}
