// Universal Control hands the cursor over within milliseconds of it touching a 1 pt strip at the
// screen edge. The fence simply never lets the cursor reach that strip.
import Cocoa

enum Edge: String, CaseIterable {
  case left, right, top, bottom
  var label: Text { self == .left ? .left : self == .right ? .right : self == .top ? .top : .bottom }
  static var guarded: Set<Edge> {
    get { (UserDefaults.standard.stringArray(forKey: "edges")).map { Set($0.compactMap(Edge.init)) } ?? [.left, .right] }
    set { UserDefaults.standard.set(newValue.map(\.rawValue).sorted(), forKey: "edges") }
  }
}

let fenceMargin: CGFloat = 4

/// Where the cursor should be instead, or nil when it is fine where it is.
func fenced(_ p: CGPoint, displays: [CGRect], edges: Set<Edge>) -> CGPoint? {
  guard let d = displays.first(where: { $0.contains(p) }) ?? displays.first(where: { $0.insetBy(dx: -1, dy: -1).contains(p) }) else { return nil }
  let x = min(max(p.x, d.minX), d.maxX - 1), y = min(max(p.y, d.minY), d.maxY - 1)
  // An edge shared with another display of this Mac stays open.
  func open(_ x: CGFloat, _ y: CGFloat) -> Bool { displays.contains { $0 != d && $0.contains(CGPoint(x: x, y: y)) } }
  var q = p
  if edges.contains(.left), p.x < d.minX + fenceMargin, !open(d.minX - 1, y) { q.x = d.minX + fenceMargin }
  if edges.contains(.right), p.x > d.maxX - 1 - fenceMargin, !open(d.maxX, y) { q.x = d.maxX - 1 - fenceMargin }
  if edges.contains(.top), p.y < d.minY + fenceMargin, !open(x, d.minY - 1) { q.y = d.minY + fenceMargin }
  if edges.contains(.bottom), p.y > d.maxY - 1 - fenceMargin, !open(x, d.maxY) { q.y = d.maxY - 1 - fenceMargin }
  return q == p ? nil : q
}

/// Watches mouse movement only. Keystrokes, clicks and scrolling never reach this app.
enum Fence {
  private(set) static var tap: CFMachPort?
  static var edges = Edge.guarded
  private static var displays: [CGRect] = []
  private static var active = false

  static func loadDisplays() {
    var n: UInt32 = 0; CGGetActiveDisplayList(0, nil, &n)
    var ids = [CGDirectDisplayID](repeating: 0, count: Int(n)); CGGetActiveDisplayList(n, &ids, &n)
    displays = ids.prefix(Int(n)).map { CGDisplayBounds($0) }
  }
  /// Needs Accessibility. Returns false without it.
  static func prepare() -> Bool {
    loadDisplays()
    CGEventSource(stateID: .combinedSessionState)?.localEventsSuppressionInterval = 0
    guard AXIsProcessTrusted() else { return false }
    let moves: [CGEventType] = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
    guard let t = CGEvent.tapCreate(tap: .cghidEventTap, place: .headInsertEventTap, options: .defaultTap,
                                    eventsOfInterest: moves.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }, callback: { _, type, event, _ in
      Fence.handle(type, event); return Unmanaged.passUnretained(event)
    }, userInfo: nil) else { return false }
    CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, t, 0), .commonModes)
    CGEvent.tapEnable(tap: t, enable: false)
    tap = t; return true
  }
  static func set(active on: Bool) {
    active = on
    if let tap { CGEvent.tapEnable(tap: tap, enable: on) }
  }
  private static func handle(_ type: CGEventType, _ event: CGEvent) {
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
      // Only ever re-enable here. Disabling from this callback triggers it again, forever.
      if active, let tap { CGEvent.tapEnable(tap: tap, enable: true) }
    } else if active, let q = fenced(event.location, displays: displays, edges: edges) {
      CGWarpMouseCursorPosition(q); CGAssociateMouseAndMouseCursorPosition(1)
      event.location = q
    }
  }
}
