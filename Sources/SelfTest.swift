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

  func wait(_ keys: Set<Int>, button: Bool = false, repeated: Double = 60, waited: Double = 0) -> Bool { Held.shouldWait(keys: keys, button: button, sinceKeyDown: repeated, waited: waited) }
  check("a key that is really held is waited for", wait([48], repeated: 0.1, waited: 300))
  check("a key that macOS only thinks is held is not", !wait([48]) && !wait([]))
  check("Shift or a mouse button is waited for, but not forever", wait([56]) && wait([], button: true) && !wait([56], waited: 10) && !wait([], button: true, waited: 10))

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

  /// A stand-in for networksetup that writes down what it was asked for. Returns whether it worked, and the requests.
  func restart(obeys: Bool) -> (Bool, [String]) {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), tool = folder.appendingPathComponent("tool").path
    defer { try? FileManager.default.removeItem(at: folder) }
    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let script = "#!/bin/sh\n[ $1 = -getairportpower ] && echo \"Wi-Fi Power ($2): \(obeys ? "Off" : "On")\" || echo \"$2 $3\" >>\"$0.log\"\n"
    FileManager.default.createFile(atPath: tool, contents: Data(script.utf8), attributes: [.posixPermissions: 0o755])
    let ok = Link.turnOffAndOn("en9", tool: tool, pause: 0)
    return (ok, ((try? String(contentsOfFile: tool + ".log", encoding: .utf8)) ?? "").split(separator: "\n").map(String.init))
  }
  check("reconnecting turns Wi-Fi off and then on", restart(obeys: true) == (true, ["en9 off", "en9 on"]))
  check("Wi-Fi that didn't go off is reported, and turned on anyway", restart(obeys: false) == (false, ["en9 off", "en9 on"]))

  let code = PairingCode.random()
  check("a pairing code survives being read out and typed in", PairingCode.read(PairingCode.pretty(code).lowercased() + " ") == code && PairingCode.read("oil0-0000 0000-000z") == "011000000000000Z" && PairingCode.random() != code)
  check("anything else is not a pairing code", ["", "1234", code + "0", String(code.dropLast()) + "U", String(code.dropLast()) + "é"].allSatisfy { PairingCode.read($0) == nil })
  let two: [Int16] = [1, -2, 300, -400], sent = SoundLink.message(frames: 2, volume: 0.5, samples: two)
  check("a sound message says how long and how loud it is", sent.count == 12 && SoundLink.header(sent.prefix(4)).map { $0.frames == 2 && abs($0.volume - 0.5) < 0.001 } == true)
  check("nonsense from the network is refused", SoundLink.header(Data([1, 0, 0])) == nil && SoundLink.header(Data([0xFF, 0xFF, 0, 0])) == nil)

  /// Plays a 1 kHz tone through the buffer, with one clock faster than the other. Returns what came out.
  func through(seconds: Int, clock: Double = 1, volume: Float = 1, hiccup: ClosedRange<Double>? = nil) -> (out: [Float], buffer: SoundBuffer) {
    let b = SoundBuffer(); var out: [Float] = [], n = 0, l = [Float](repeating: 0, count: 512), r = l, due = 0.0, held: [[Int16]] = []
    for block in 0..<(seconds * 48000 / 512) {
      due += 512 * clock
      while Double(n + 480) <= due {
        held.append((0..<480).flatMap { i -> [Int16] in let v = Int16(16000 * sin(Double(n + i) * 2 * .pi * 1000 / 48000)); return [v, v] }); n += 480
      }
      if hiccup?.contains(Double(block * 512) / 48000) != true { for h in held { b.write(h, frames: 480, volume: volume) }; held = [] }
      b.read(&l, &r, frames: 512); out += l
    }
    return (out, b)
  }
  /// The largest jump between neighbours. A clean tone of this loudness never exceeds 0.065, a click does.
  func jump(_ s: ArraySlice<Float>) -> Float { zip(s, s.dropFirst()).map { abs($0 - $1) }.max() ?? 0 }
  func loudness(_ s: ArraySlice<Float>) -> Float { (s.reduce(0) { $0 + $1 * $1 } / Float(s.count)).squareRoot() }
  let plain = through(seconds: 3), full = loudness(plain.out.suffix(48000))
  check("sound comes out as it went in, a moment later", abs(full - 0.345) < 0.005 && plain.buffer.gaps == 0 && jump(plain.out.suffix(96000)) < 0.066)
  check("it starts with silence, never with noise", plain.out.prefix(2048).allSatisfy { $0 == 0 })
  for clock in [0.999, 1.001] {
    let drift = through(seconds: 120, clock: clock)
    check("two minutes with a clock off by \(clock > 1 ? "+" : "-")0.1 %: no gap, no click, no delay building up", drift.buffer.gaps == 0 && abs(drift.buffer.level - drift.buffer.target) < 600 && jump(drift.out.suffix(110 * 48000)) < 0.066)
  }
  let hiccup = through(seconds: 6, hiccup: 2.0...2.2)
  check("after a network hiccup it goes on and leaves more room", hiccup.buffer.gaps == 1 && hiccup.buffer.target > SoundBuffer.start && jump(hiccup.out.suffix(96000)) < 0.066)
  check("half the volume is half the volume", abs(loudness(through(seconds: 2, volume: 0.5).out.suffix(24000)) - full / 2) < 0.005)

  let keys = Set(KeyMap.nothing.compactMap { $0[KeyMap.source]?.intValue })
  check("letters, modifiers and Esc are mapped to nothing", [0x04, 0x29, 0xE0, 0xE3, 0xE7].allSatisfy { keys.contains(0x7_0000_0000 | $0) })
  check("power and lock buttons are left alone", !keys.contains(0x7_0000_0066) && !keys.contains(0xC_0000_0030) && !keys.contains(0xC_0000_019E))
  check("our own mapping is never saved as yours", KeyMap.isNothing(KeyMap.nothing) && !KeyMap.isNothing([[KeyMap.source: 1, KeyMap.target: 2]]) && !KeyMap.isNothing([]))
  check("every text exists in every language", Text.allCases.allSatisfy { t in Language.allCases.allSatisfy { !t.text(in: $0).isEmpty } })
  print(failed == 0 ? "all good" : "\(failed) failed"); exit(failed == 0 ? 0 : 1)
}
