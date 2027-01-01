// The menu bar item.
import Cocoa
import ServiceManagement

enum Mode: String, CaseIterable {
  case free, here, solo, away
  var fence: Bool { self == .here || self == .solo }
  var label: Text { self == .free ? .free : self == .here ? .here : self == .solo ? .solo : .away }
  var symbol: String { self == .free ? "arrow.left.arrow.right" : self == .here ? "lock" : self == .solo ? "lock.fill" : "rectangle.portrait.and.arrow.right" }
  static var current: Mode {
    get { Mode(rawValue: UserDefaults.standard.string(forKey: "mode") ?? "") ?? .free }
    set { UserDefaults.standard.set(newValue.rawValue, forKey: "mode") }
  }
}

final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
  private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
  private let menu = NSMenu()
  private let hasBuiltIn = BuiltIn.exists
  private var allowed = false, waiting: Timer?

  func applicationDidFinishLaunching(_ n: Notification) {
    if hasBuiltIn { startHelper() }
    allowed = Fence.prepare(); Wheel.apply(); AltTab.apply(); CtrlCmd.start(); SoundIn.shared.apply(); SoundOut.shared.apply(); Updater.start()
    NSApp.mainMenu = SoundDialog.editMenu
    NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { _ in Fence.loadDisplays() }
    item.autosaveName = "main"; menu.delegate = self; item.menu = menu
    select(Mode.current == .solo && !hasBuiltIn ? .here : Mode.current)
    log.notice("started, allowed: \(self.allowed, privacy: .public)")
  }
  private func startHelper() {
    let p = Process(); p.executableURL = Bundle.main.executableURL; p.arguments = ["--built-in-helper"]
    p.terminationHandler = { [weak self] _ in DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self?.startHelper() } }
    do { try p.run() } catch { log.error("helper failed: \(error.localizedDescription, privacy: .public)") }
  }

  private func select(_ m: Mode) {
    Mode.current = m
    Fence.set(active: m.fence)
    askIfNeeded()
    let name = "\(Text.title.localized): \(m.label.localized)"
    let image = NSImage(systemSymbolName: m.symbol, accessibilityDescription: name); image?.isTemplate = true
    item.button?.image = image; item.button?.toolTip = name
    DispatchQueue.global().async { UniversalControl.set(disabled: m == .away) }
    log.notice("mode: \(m.rawValue, privacy: .public)")
  }

  private var needsPermission: Bool { !allowed && (Mode.current.fence || Wheel.reversed || AltTab.chosen != .off) }
  private func askIfNeeded() { if needsPermission { askPermission() } }
  /// A running process may not notice that it was allowed, so a fresh one checks, then we start over.
  private func askPermission() {
    _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
    guard waiting == nil else { return }
    waiting = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { _ in
      guard run(Bundle.main.executablePath!, ["--trusted"]) == 0 else { return }
      log.notice("allowed, restarting"); run("/usr/bin/open", ["-n", Bundle.main.bundlePath]); exit(0)
    }
  }

  func menuNeedsUpdate(_ menu: NSMenu) {
    func add(_ to: NSMenu, _ title: String, _ action: Selector? = nil, on: Bool = false, value: String? = nil) {
      let i = NSMenuItem(title: title, action: action, keyEquivalent: ""); i.target = self
      i.state = on ? .on : .off; i.representedObject = value; to.addItem(i)
    }
    func submenu(_ title: String, _ fill: (NSMenu) -> Void) {
      let i = NSMenuItem(title: title, action: nil, keyEquivalent: ""), m = NSMenu(); fill(m); i.submenu = m; menu.addItem(i)
    }
    let mode = Mode.current
    menu.removeAllItems()
    add(menu, Text.title.localized)
    for m in Mode.allCases where m != .solo || hasBuiltIn { add(menu, m.label.localized, #selector(pickMode), on: m == mode, value: m.rawValue) }
    if needsPermission {
      menu.addItem(.separator()); add(menu, Text.needsPermission.localized, #selector(openSettings))
    } else if mode == .solo {
      CFPreferencesAppSynchronize(kCFPreferencesCurrentApplication)
      menu.addItem(.separator())
      add(menu, (BuiltIn.isOff ? Text.builtInOff : .builtInWaiting).localized); add(menu, Text.emergency.localized)
    }
    if mode != .away && (Link.isRestarting || Link.canRestart) {
      menu.addItem(.separator())
      add(menu, (Link.isRestarting ? Text.reconnecting : .reconnect).localized, Link.isRestarting ? nil : #selector(reconnect))
    }
    menu.addItem(.separator())
    add(menu, Text.reverseWheel.localized, #selector(toggleWheel), on: Wheel.reversed)
    submenu(Text.keyboard.localized) { m in
      add(m, Text.swapKeys.localized)
      for k in CtrlCmd.allCases where k != .builtIn || hasBuiltIn { add(m, k.label.localized, #selector(toggleSwap), on: CtrlCmd.chosen.contains(k), value: k.rawValue) }
      m.addItem(.separator()); add(m, Text.altTab.localized)
      for t in AltTab.allCases { add(m, t.label.localized, #selector(pickAltTab), on: t == AltTab.chosen, value: t.rawValue) }
    }
    submenu(Text.sound.localized) { m in
      if SoundOut.isPossible {
        add(m, Text.soundOn.localized)
        add(m, Text.soundHere.localized, #selector(pickSound), on: SoundOut.chosen == nil)
        for name in SoundOut.macs.keys.sorted() { add(m, name, #selector(pickSound), on: name == SoundOut.chosen, value: name) }
        add(m, Text.soundElsewhere.localized, #selector(addMac))
        let out = SoundOut.shared.state
        if let problem: Text = out == .connecting ? .soundConnecting : out == .noAnswer ? .soundNoAnswer : out == .wrongCode ? .soundWrongCode : out == .failed ? .soundFailed : nil { add(m, problem.localized) }
        if out == .notAllowed { add(m, Text.soundPermission.localized, #selector(openSoundSettings)) }
        if !SoundOut.macs.isEmpty { add(m, Text.soundForget.localized, #selector(forgetMacs)) }
        m.addItem(.separator())
      }
      add(m, Text.soundAllow.localized, #selector(toggleSoundIn), on: SoundIn.allowed)
      if SoundIn.allowed { add(m, Text.soundCode.localized, #selector(showCode)); if SoundIn.shared.isPlaying { add(m, Text.soundIn.localized) } }
    }
    submenu(Text.edges.localized) { m in for e in Edge.allCases { add(m, e.label.localized, #selector(toggleEdge), on: Fence.edges.contains(e), value: e.rawValue) } }
    submenu(Text.language.localized) { m in for l in Language.allCases { add(m, l.name, #selector(pickLanguage), on: l == .current, value: l.rawValue) } }
    add(menu, Text.openAtLogin.localized, #selector(toggleLogin), on: SMAppService.mainApp.status == .enabled)
    if Updater.canUpdate {
      submenu(Text.updates.localized) { m in
        add(m, "Universal Self-Control \(Updater.version)")
        add(m, Text.updateAuto.localized, #selector(toggleUpdates), on: Updater.automatic); add(m, Text.updateNow.localized, #selector(updateNow))
      }
    }
    add(menu, Text.quit.localized, #selector(quit))
  }
  @objc private func pickMode(_ s: NSMenuItem) { (s.representedObject as? String).flatMap(Mode.init).map(select) }
  @objc private func pickLanguage(_ s: NSMenuItem) {
    (s.representedObject as? String).flatMap(Language.init).map { Language.current = $0 }; select(Mode.current)
  }
  @objc private func toggleEdge(_ s: NSMenuItem) {
    guard let e = (s.representedObject as? String).flatMap(Edge.init) else { return }
    Fence.edges.formSymmetricDifference([e]); Edge.guarded = Fence.edges
  }
  @objc private func reconnect() {
    Link.restart { ok in
      guard !ok else { return }
      let alert = NSAlert(); alert.messageText = Text.reconnectFailed.localized
      NSApp.activate(ignoringOtherApps: true); alert.runModal()
    }
  }
  @objc private func toggleWheel() {
    Wheel.reversed.toggle(); Wheel.apply(); askIfNeeded()
  }
  @objc private func toggleSwap(_ s: NSMenuItem) { (s.representedObject as? String).flatMap(CtrlCmd.init).map(CtrlCmd.toggle) }
  @objc private func pickAltTab(_ s: NSMenuItem) {
    (s.representedObject as? String).flatMap(AltTab.init).map { AltTab.chosen = $0 }; AltTab.apply(); askIfNeeded()
  }
  @objc private func pickSound(_ s: NSMenuItem) { SoundOut.chosen = s.representedObject as? String; SoundOut.shared.apply() }
  @objc private func addMac() {
    guard let (name, code) = SoundDialog.askForMac() else { return }
    SoundOut.macs[name] = code; SoundOut.chosen = name; SoundOut.shared.apply()
  }
  @objc private func forgetMacs() { SoundOut.chosen = nil; SoundOut.macs = [:]; SoundOut.shared.apply() }
  @objc private func toggleSoundIn() { SoundIn.allowed.toggle(); SoundIn.shared.apply(); if SoundIn.allowed { SoundDialog.showCode() } }
  @objc private func showCode() { SoundDialog.showCode() }
  @objc private func openSoundSettings() { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AudioCapture")!) }
  @objc private func toggleUpdates() { Updater.automatic.toggle(); if Updater.automatic { Updater.look() } }
  @objc private func updateNow() {
    Updater.look { result in
      let alert = NSAlert(); var failed = false
      switch result {
      case .success(nil): alert.messageText = Text.upToDate.localized; alert.informativeText = Updater.version
      case let .success(new?): alert.messageText = Text.updated.localized; alert.informativeText = new
      case let .failure(error): failed = true; alert.messageText = Text.updateFailed.localized; alert.informativeText = String(describing: error).prefix(200) + ""
      }
      alert.addButton(withTitle: "OK"); if failed { alert.addButton(withTitle: Text.cancel.localized) }
      NSApp.activate(ignoringOtherApps: true)
      if alert.runModal() == .alertFirstButtonReturn && failed { NSWorkspace.shared.open(URL(string: "https://github.com/Thominho/universal-self-control/releases/latest")!) }
    }
  }
  @objc private func toggleLogin() {
    let me = SMAppService.mainApp
    do { if me.status == .enabled { try me.unregister() } else { try me.register() } } catch { log.error("login item: \(error.localizedDescription, privacy: .public)") }
    if me.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
  }
  @objc private func openSettings() { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!) }
  @objc private func quit() { UniversalControl.set(disabled: false); CtrlCmd.undo(); exit(0) }   // the helper notices and puts the built-in devices back
}
