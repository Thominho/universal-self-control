// Swaps the left Ctrl and Cmd keys, so that Ctrl+C and Ctrl+V work the way PC hands expect.
// Set per keyboard: keys from the other Mac may already arrive swapped, and swapping them
// again would undo it. Any other key mapping a keyboard has is kept.
import Cocoa
import IOKit.hid

extension KeyMap {
  private static let ctrl = NSNumber(value: 0x7_0000_00E0), cmd = NSNumber(value: 0x7_0000_00E3)
  private static let swap: Pairs = [[source: ctrl, target: cmd], [source: cmd, target: ctrl]]
  static func with(_ m: Pairs, swapped: Bool) -> Pairs {
    swapped ? m.filter { $0[source] != ctrl && $0[source] != cmd } + swap : m.filter { !swap.contains($0) }
  }
  static func current(of s: IOHIDServiceClient) -> Pairs {
    let own = IOHIDServiceClientCopyProperty(s, "UserKeyMapping" as CFString) as? Pairs
    return own ?? IOHIDEventSystemClientCopyProperty(BuiltIn.hid, "UserKeyMapping" as CFString) as? Pairs ?? []
  }
  @discardableResult static func set(_ m: Pairs, on s: IOHIDServiceClient) -> Bool {
    guard let match = try? JSONSerialization.data(withJSONObject: ["PrimaryUsagePage": 1, "PrimaryUsage": 6, "Product": BuiltIn.product(s)]) else { return false }
    return run("/usr/bin/hidutil", ["property", "--matching", String(data: match, encoding: .utf8)!, "--set", json(m)]) == 0
  }
}

enum CtrlCmd: String, CaseIterable {
  case builtIn, shared
  var label: Text { self == .builtIn ? .onBuiltIn : .onShared }

  static var chosen: Set<CtrlCmd> {
    get { Set((UserDefaults.standard.stringArray(forKey: "swapCtrlCmd") ?? []).compactMap(CtrlCmd.init)) }
    set { UserDefaults.standard.set(newValue.map(\.rawValue).sorted(), forKey: "swapCtrlCmd") }
  }
  private static var done: [UInt64: Int] = [:], timer: Timer?
  private static let queue = DispatchQueue(label: "ctrl-cmd")

  private var keyboards: [IOHIDServiceClient] {
    if self == .builtIn { return BuiltIn.keyboard.map { [$0] } ?? [] }
    return BuiltIn.services().filter { BuiltIn.product($0).hasPrefix("V-") && IOHIDServiceClientConformsTo($0, 1, 6) != 0 }
  }
  private func set(_ swapped: Bool) {
    if self == .builtIn && BuiltIn.isOff {   // it comes back with the saved mapping, so change that one
      let saved = UserDefaults.standard.array(forKey: "savedKeyMapping") as? KeyMap.Pairs ?? []
      UserDefaults.standard.set(KeyMap.with(saved, swapped: swapped), forKey: "savedKeyMapping"); return
    }
    for k in keyboards { KeyMap.set(KeyMap.with(KeyMap.current(of: k), swapped: swapped), on: k) }
  }
  static func toggle(_ which: CtrlCmd) {
    chosen.formSymmetricDifference([which])
    let on = chosen.contains(which)
    queue.async { BuiltIn.refresh(); which.set(on); log.notice("Ctrl and Cmd swapped on \(which.rawValue, privacy: .public): \(on, privacy: .public)") }
    start()
  }
  /// The mapping belongs to a connected keyboard, so watch for new ones. Twice, because a fresh one may not listen yet.
  static func start() {
    timer?.invalidate(); timer = nil
    guard !chosen.isEmpty else { return }
    func check() {
      let which = chosen
      queue.async {
        BuiltIn.refresh()
        for w in which {
          let ids = w.keyboards.compactMap { (IOHIDServiceClientGetRegistryID($0) as? NSNumber)?.uint64Value }
          guard ids.contains(where: { done[$0, default: 0] < 2 }) else { continue }
          w.set(true); for id in ids { done[id, default: 0] += 1 }
        }
      }
    }
    check(); timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { _ in check() }
  }
  static func undo() { queue.sync { BuiltIn.refresh(); for w in chosen { w.set(false) } } }
}
