// The two windows for pairing: one shows the code, the other asks for it.
import Cocoa
import Network

enum SoundDialog {
  /// Without an Edit menu, Cmd+V does nothing, even though nobody ever sees the menu.
  static var editMenu: NSMenu {
    let main = NSMenu(), item = NSMenuItem(), edit = NSMenu(title: "Edit")
    edit.addItem(withTitle: "Cut", action: #selector(NSText.cut), keyEquivalent: "x")
    edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
    edit.addItem(withTitle: "Paste", action: #selector(NSText.paste), keyEquivalent: "v")
    edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll), keyEquivalent: "a")
    item.submenu = edit; main.addItem(item); return main
  }

  static func showCode() {
    while true {
      let alert = NSAlert(); alert.messageText = Text.codeTitle.localized
      alert.informativeText = "\(PairingCode.pretty(SoundIn.code))\n\n\(Text.codeHelp.localized)"
      for t in [Text.copy, .cancel, .newCode] { alert.addButton(withTitle: t == .cancel ? "OK" : t.localized) }
      NSApp.activate(ignoringOtherApps: true)
      switch alert.runModal() {
      case .alertFirstButtonReturn: NSPasteboard.general.clearContents(); NSPasteboard.general.setString(PairingCode.pretty(SoundIn.code), forType: .string); return
      case .alertThirdButtonReturn: SoundIn.newCode(); SoundIn.shared.apply()   // Macs that know the old one have to pair again
      default: return
      }
    }
  }

  /// Shows the Macs that let others play, and asks for the code of one of them.
  static func askForMac() -> (name: String, code: String)? {
    let list = NSPopUpButton(frame: NSRect(x: 0, y: 34, width: 280, height: 26)), field = NSTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
    list.addItem(withTitle: Text.searching.localized); list.isEnabled = false; field.placeholderString = "\(Text.codeHint.localized): XXXX-XXXX-XXXX-XXXX"
    let box = NSView(frame: NSRect(x: 0, y: 0, width: 280, height: 62)); box.addSubview(list); box.addSubview(field)
    let browser = NWBrowser(for: .bonjour(type: SoundLink.service, domain: nil), using: NWParameters())
    browser.browseResultsChangedHandler = { found, _ in
      let names = found.compactMap { r -> String? in if case let .service(name, _, _, _) = r.endpoint, name != SoundIn.shared.name { return name } else { return nil } }.sorted()
      let before = list.titleOfSelectedItem
      list.removeAllItems(); list.addItems(withTitles: names.isEmpty ? [Text.searching.localized] : names); list.isEnabled = !names.isEmpty
      if let before, names.contains(before) { list.selectItem(withTitle: before) }
    }
    browser.start(queue: .main); defer { browser.cancel() }
    var help = Text.addHelp
    while true {
      let alert = NSAlert(); alert.messageText = Text.addTitle.localized; alert.informativeText = help.localized; alert.accessoryView = box
      alert.addButton(withTitle: Text.connect.localized); alert.addButton(withTitle: Text.cancel.localized)
      alert.window.initialFirstResponder = field; NSApp.activate(ignoringOtherApps: true)
      guard alert.runModal() == .alertFirstButtonReturn else { return nil }
      if list.isEnabled, let name = list.titleOfSelectedItem, let code = PairingCode.read(field.stringValue) { return (name, code) }
      help = list.isEnabled ? .badCode : .addHelp
    }
  }
}
