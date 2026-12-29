// Makes Alt+Tab work like on a PC. While left Alt is held and Tab is pressed, Alt poses as Cmd (the
// macOS app switcher) or as Ctrl (the default shortcut of the AltTab app) until it is let go.
// This is the only part that sees keys, and only while it is turned on. It looks for Alt and Tab,
// passes everything else on untouched and records nothing.
import Cocoa

enum AltTab: String, CaseIterable {
  case off, cmd, ctrl
  var label: Text { self == .off ? .altTabOff : self == .cmd ? .altTabCmd : .altTabCtrl }
  static var chosen: AltTab {
    get { AltTab(rawValue: UserDefaults.standard.string(forKey: "altTab") ?? "") ?? .off }
    set { UserDefaults.standard.set(newValue.rawValue, forKey: "altTab") }
  }

  static let tab: Int64 = 48, leftAlt: Int64 = 58
  static let alt: UInt64 = 0x80020, anyCtrl: UInt64 = 0x40000, anyCmd: UInt64 = 0x100000
  var key: Int64 { self == .ctrl ? 59 : 55 }
  var flags: UInt64 { self == .ctrl ? 0x40001 : 0x100008 }

  enum Kind { case down, up, modifiers }
  enum Output: Equatable { case modifier(Int64, Bool, UInt64), same(UInt64) }
  /// Decides what replaces an event. nil lets it through.
  struct Bridge {
    var target: AltTab, active = false
    private func pose(_ f: UInt64) -> UInt64 { (f & ~AltTab.alt) | target.flags }
    mutating func handle(_ kind: Kind, _ code: Int64, _ f: UInt64) -> [Output]? {
      if !active {
        guard target != .off, kind == .down, code == AltTab.tab, f & 0x20 != 0, f & (AltTab.anyCtrl | AltTab.anyCmd) == 0 else { return nil }
        active = true
        return [.modifier(AltTab.leftAlt, false, f & ~AltTab.alt), .modifier(target.key, true, pose(f)), .same(pose(f))]
      }
      if kind == .modifiers, f & 0x20 == 0 { active = false; return [.modifier(target.key, false, f & ~target.flags)] }
      return [.same(pose(f))]
    }
    mutating func letGo() -> [Output] {
      guard active else { return [] }
      active = false; return [.modifier(target.key, false, 0x100)]
    }
  }

  private static var bridge = Bridge(target: .off), tap: CFMachPort?
  private static let mine: Int64 = 0x5553_4354   // marks our own events
  private static let source: CGEventSource? = { let s = CGEventSource(stateID: .hidSystemState); s?.localEventsSuppressionInterval = 0; return s }()

  private static func post(_ outputs: [Output], _ original: CGEvent?) {
    for o in outputs {
      let e: CGEvent?
      switch o {
      case let .modifier(code, down, f):
        e = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(code), keyDown: down)
        e?.type = .flagsChanged; e?.flags = CGEventFlags(rawValue: f)
      case let .same(f): e = original?.copy(); e?.flags = CGEventFlags(rawValue: f)
      }
      e?.setIntegerValueField(.eventSourceUserData, value: mine)
      e?.post(tap: .cghidEventTap)
    }
  }
  /// Returns true when the event was replaced.
  private static func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
      post(bridge.letGo(), nil)
      if bridge.target != .off, let tap { CGEvent.tapEnable(tap: tap, enable: true) }
      return false
    }
    if event.getIntegerValueField(.eventSourceUserData) == mine { return false }
    let kind: Kind = type == .keyDown ? .down : type == .keyUp ? .up : .modifiers
    guard let outputs = bridge.handle(kind, event.getIntegerValueField(.keyboardEventKeycode), event.flags.rawValue) else { return false }
    post(outputs, event); return true
  }
  /// Needs Accessibility. While the option is off, no key ever reaches this app.
  static func apply() {
    post(bridge.letGo(), nil); bridge.target = chosen
    if chosen != .off, tap == nil, AXIsProcessTrusted() {
      let mask = [CGEventType.keyDown, .keyUp, .flagsChanged].reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
      tap = CGEvent.tapCreate(tap: .cghidEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask, callback: { _, type, event, _ in
        AltTab.handle(type, event) ? nil : Unmanaged.passUnretained(event)
      }, userInfo: nil)
      if let tap { CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes) }
    }
    if let tap { CGEvent.tapEnable(tap: tap, enable: chosen != .off) }
    log.notice("Alt+Tab: \(chosen.rawValue, privacy: .public), working: \(chosen == .off || tap != nil, privacy: .public)")
  }
}
