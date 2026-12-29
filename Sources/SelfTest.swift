// Run with --selftest. Needs no permission and changes nothing.
import Cocoa

func selfTest() -> Never {
  var failed = 0
  func check(_ name: String, _ ok: Bool) { print(ok ? "ok   " : "FAIL ", name); if !ok { failed += 1 } }

  let laptop = CGRect(x: 0, y: 0, width: 1512, height: 982), monitor = CGRect(x: 1512, y: 0, width: 2560, height: 1440)
  func at(_ x: CGFloat, _ y: CGFloat, _ e: Set<Edge> = [.left, .right], _ d: [CGRect]? = nil) -> CGPoint? { fenced(CGPoint(x: x, y: y), displays: d ?? [laptop, monitor], edges: e) }
  check("left edge stops the cursor", at(0, 500) == CGPoint(x: 4, y: 500))
  check("left edge, just past the screen", at(-0.5, 500) == CGPoint(x: 4, y: 500))
  check("4 pt from the edge is fine", at(4, 500) == nil)
  check("the middle is fine", at(700, 500) == nil)
  check("right edge stops the cursor", at(4071, 700) == CGPoint(x: 4067, y: 700))
  check("moving between own displays is fine", at(1511.5, 500) == nil && at(1512, 500) == nil)
  check("edge below the smaller display is guarded", at(1512, 1200) == CGPoint(x: 1516, y: 1200))
  check("top and bottom are open unless chosen", at(700, 0) == nil && at(700, 981) == nil)
  check("top edge when chosen", at(700, 0, [.top]) == CGPoint(x: 700, y: 4))
  check("bottom edge when chosen", at(700, 981.5, [.bottom]) == CGPoint(x: 700, y: 977))
  check("corner stops both ways", at(0, 0, [.left, .top]) == CGPoint(x: 4, y: 4))
  check("no edges, no fence", at(0, 0, []) == nil)
  check("a fenced point stays put", at(4067, 700) == nil && at(4, 4, [.left, .top]) == nil)

  var g = BuiltInGuard()
  func block(solo: Bool = true, present: Bool = true, locked: Bool = false, used: Bool = false, idle: Double = 0) -> Bool { g.shouldBlock(solo: solo, sharedPresent: present, locked: locked, sharedUsed: used, idle: idle) }
  check("built-in stays on until the shared mouse moves", !block())
  check("then it goes off", block(used: true))
  check("and stays off", block(idle: 600))
  check("15 idle minutes bring it back", !block(idle: 901) && !block(idle: 1))
  check("losing the shared devices brings it back", block(used: true) && !block(present: false, used: true))
  check("a locked screen brings it back", block(used: true) && !block(locked: true, used: true) && !block())
  check("another mode brings it back", block(used: true) && !block(solo: false, used: true))

  func scroll(_ unit: CGScrollEventUnit) -> CGEvent { CGEvent(scrollWheelEvent2Source: nil, units: unit, wheelCount: 2, wheel1: 3, wheel2: -2, wheel3: 0)! }
  func deltas(_ e: CGEvent) -> [Double] {
    [.scrollWheelEventDeltaAxis1, .scrollWheelEventPointDeltaAxis1, .scrollWheelEventFixedPtDeltaAxis1, .scrollWheelEventDeltaAxis2, .scrollWheelEventPointDeltaAxis2, .scrollWheelEventFixedPtDeltaAxis2].map { e.getDoubleValueField($0) }
  }
  let wheel = scroll(.line), before = deltas(wheel), pad = scroll(.pixel), padBefore = deltas(pad)
  check("the mouse wheel turns around, both ways and in every unit", Wheel.flip(wheel) && before[0] == 3 && deltas(wheel) == before.map { -$0 })
  check("turning it around twice changes nothing", Wheel.flip(wheel) && deltas(wheel) == before)
  check("trackpad scrolling is left alone", !Wheel.flip(pad) && deltas(pad) == padBefore)

  let base: UInt64 = 0x100, alt = base | AltTab.alt, shift: UInt64 = 0x20002
  for t in [AltTab.cmd, .ctrl] {
    var b = AltTab.Bridge(target: t); let posed = base | t.flags, name = t.rawValue
    check("\(name): Alt, Tab and Alt+letter alone are untouched", b.handle(.modifiers, 58, alt) == nil && b.handle(.down, 48, base) == nil && b.handle(.down, 9, alt) == nil)
    check("\(name): Ctrl+Tab, Cmd+Tab and right Alt+Tab are untouched", [base | 0x40001, base | 0x100008, base | 0x80040].allSatisfy { b.handle(.down, 48, $0) == nil })
    check("\(name): Alt+Tab poses as \(name)+Tab", b.handle(.down, 48, alt) == [.modifier(58, false, base), .modifier(t.key, true, posed), .same(posed)])
    check("\(name): held through more Tabs and Shift", b.handle(.up, 48, alt) == [.same(posed)] && b.handle(.modifiers, 56, alt | shift) == [.same(posed | shift)] && b.handle(.down, 48, alt | shift) == [.same(posed | shift)])
    check("\(name): letting Alt go ends it", b.handle(.modifiers, 58, base) == [.modifier(t.key, false, base)] && b.handle(.down, 9, base) == nil)
    _ = b.handle(.down, 48, alt); check("\(name): turning it off lets the key go, once", b.letGo() == [.modifier(t.key, false, base)] && b.letGo() == [])
  }
  var none = AltTab.Bridge(target: .off); check("Alt+Tab off changes nothing", none.handle(.down, 48, alt) == nil)

  let own: KeyMap.Pairs = [[KeyMap.source: 0x7_0000_0039, KeyMap.target: 0x7_0000_0029]], swapped = KeyMap.with(own, swapped: true)
  check("Ctrl and Cmd swap is added next to your own mapping", swapped.count == 3 && swapped.contains(own[0]))
  check("adding it twice is the same as once", KeyMap.with(swapped, swapped: true) == swapped)
  check("taking it away leaves your own mapping", KeyMap.with(swapped, swapped: false) == own && KeyMap.with([], swapped: false).isEmpty)

  check("newer versions are recognized", Updater.isNewer("1.1.0", than: "1.0.0") && Updater.isNewer("1.10.0", than: "1.9.0") && Updater.isNewer("2.0.0", than: "1.9.9"))
  check("the same or an older version is not an update", !Updater.isNewer("1.1.0", than: "1.1.0") && !Updater.isNewer("1.0.9", than: "1.1.0"))
  check("only plain version tags are accepted", Updater.number(fromTag: "v1.2.3") == "1.2.3" && ["1.2.3", "v1", "v1.2.3-beta", "v1.2/../x", "latest", ""].allSatisfy { Updater.number(fromTag: $0) == nil })

  let keys = Set(KeyMap.nothing.compactMap { $0[KeyMap.source]?.intValue })
  check("letters, modifiers and Esc are mapped to nothing", [0x04, 0x29, 0xE0, 0xE3, 0xE7].allSatisfy { keys.contains(0x7_0000_0000 | $0) })
  check("power and lock buttons are left alone", !keys.contains(0x7_0000_0066) && !keys.contains(0xC_0000_0030) && !keys.contains(0xC_0000_019E))
  check("our own mapping is never saved as yours", KeyMap.isNothing(KeyMap.nothing) && !KeyMap.isNothing([[KeyMap.source: 1, KeyMap.target: 2]]) && !KeyMap.isNothing([]))
  check("every text exists in every language", Text.allCases.allSatisfy { t in Language.allCases.allSatisfy { !t.text(in: $0).isEmpty } })
  print(failed == 0 ? "all good" : "\(failed) failed"); exit(failed == 0 ? 0 : 1)
}
