// macOS has one "Natural scrolling" switch for everything. This gives the mouse wheel its own
// direction and leaves trackpads and the Magic Mouse alone.
import Cocoa

enum Wheel {
  static var reversed: Bool {
    get { UserDefaults.standard.bool(forKey: "reverseWheel") }
    set { UserDefaults.standard.set(newValue, forKey: "reverseWheel") }
  }
  private static var tap: CFMachPort?, active = false

  /// Turns a wheel event around. Returns false for trackpads, whose scrolling is continuous.
  @discardableResult static func flip(_ e: CGEvent) -> Bool {
    guard e.getIntegerValueField(.scrollWheelEventIsContinuous) == 0 else { return false }
    let axes: [(CGEventField, CGEventField, CGEventField)] = [
      (.scrollWheelEventDeltaAxis1, .scrollWheelEventPointDeltaAxis1, .scrollWheelEventFixedPtDeltaAxis1),
      (.scrollWheelEventDeltaAxis2, .scrollWheelEventPointDeltaAxis2, .scrollWheelEventFixedPtDeltaAxis2),
    ]
    for (lines, points, exact) in axes {
      let l = e.getIntegerValueField(lines), p = e.getIntegerValueField(points), x = e.getDoubleValueField(exact)
      e.setIntegerValueField(lines, value: -l)   // first, because it recalculates the other two
      e.setIntegerValueField(points, value: -p); e.setDoubleValueField(exact, value: -x)
    }
    return true
  }
  /// Needs Accessibility. Without the option turned on, no scrolling ever reaches this app.
  static func apply() {
    active = reversed
    if active, tap == nil, AXIsProcessTrusted() {
      tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .tailAppendEventTap, options: .defaultTap,
                              eventsOfInterest: 1 << CGEventType.scrollWheel.rawValue, callback: { _, type, event, _ in
        if type == .scrollWheel { Wheel.flip(event) } else if Wheel.active, let tap = Wheel.tap { CGEvent.tapEnable(tap: tap, enable: true) }
        return Unmanaged.passUnretained(event)
      }, userInfo: nil)
      if let tap { CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes) }
    }
    if let tap { CGEvent.tapEnable(tap: tap, enable: active) }
    log.notice("wheel reversed: \(active && tap != nil, privacy: .public)")
  }
}
