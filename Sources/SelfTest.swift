// Run with --selftest. Needs no permission and changes nothing.
import Foundation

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

  let keys = Set(KeyMap.nothing.compactMap { $0[KeyMap.source]?.intValue })
  check("letters, modifiers and Esc are mapped to nothing", [0x04, 0x29, 0xE0, 0xE3, 0xE7].allSatisfy { keys.contains(0x7_0000_0000 | $0) })
  check("power and lock buttons are left alone", !keys.contains(0x7_0000_0066) && !keys.contains(0xC_0000_0030) && !keys.contains(0xC_0000_019E))
  check("our own mapping is never saved as yours", KeyMap.isNothing(KeyMap.nothing) && !KeyMap.isNothing([[KeyMap.source: 1, KeyMap.target: 2]]) && !KeyMap.isNothing([]))
  check("every text exists in every language", Text.allCases.allSatisfy { t in Language.allCases.allSatisfy { !t.text(in: $0).isEmpty } })
  print(failed == 0 ? "all good" : "\(failed) failed"); exit(failed == 0 ? 0 : 1)
}
