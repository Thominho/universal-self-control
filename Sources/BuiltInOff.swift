// Turns the built-in keyboard and trackpad off at the driver level.
//
// Dropping their events in an event tap is not enough: Universal Control watches the devices
// further down, and a single touch there sends the shared keyboard and mouse back to the other
// Mac. So the trackpad's gesture parser is switched off, and every key is mapped to nothing in the
// keyboard's own filter, which runs before the Universal Control one.
//
// Runs as a child process of the app. Nothing here survives a restart of the Mac.
import Cocoa
import IOKit.hid

/// Decides when the built-in devices are off. When in doubt, they stay on.
struct BuiltInGuard {
  static let idleLimit = 900.0
  private var armed = false
  mutating func shouldBlock(solo: Bool, sharedPresent: Bool, locked: Bool, sharedUsed: Bool, idle: Double) -> Bool {
    if !solo || !sharedPresent || locked { armed = false; return false }
    if sharedUsed { armed = true } else if idle > BuiltInGuard.idleLimit { armed = false }
    return armed
  }
  mutating func reset() { armed = false }
}

/// Turning a keyboard off while one of its keys is down would leave that key "pressed" for good, so wait for it.
/// But macOS itself sometimes believes in a key that nobody holds, for example when the cursor went to the other
/// Mac before the key came up. A held key keeps repeating, a forgotten one is silent. Ctrl, Shift and the like
/// and the mouse buttons never repeat, so those get ten seconds.
enum Held {
  static let modifiers = Set(54...63)
  static func shouldWait(keys: Set<Int>, button: Bool, sinceKeyDown: Double, waited: Double) -> Bool {
    if !keys.subtracting(modifiers).isEmpty && sinceKeyDown < 2.5 { return true }
    return (button || !keys.isDisjoint(with: modifiers)) && waited < 10
  }
}

enum KeyMap {
  typealias Pairs = [[String: NSNumber]]
  static let source = "HIDKeyboardModifierMappingSrc", target = "HIDKeyboardModifierMappingDst"
  /// Every key except the power and lock buttons, mapped to nothing.
  static let nothing: Pairs = {
    let keyboard = (1...0xE7).filter { $0 != 0x66 }.map { 0x7_0000_0000 | $0 }
    let media = (1...0x2A0).filter { ![0x30, 0x40, 0x19E].contains($0) }.map { 0xC_0000_0000 | $0 }
    let apple = (1...0x3F).map { 0xFF01_0000_0000 | $0 } + (1...0x1F).map { 0xFF_0000_0000 | $0 } + [0x1_0000_009B]
    return (keyboard + media + apple).map { [source: NSNumber(value: $0), target: 0] }
  }()
  static func isNothing(_ m: Pairs) -> Bool { m.count > 500 && m.allSatisfy { $0[target] == 0 } }
  static func json(_ m: Pairs) -> String {
    let data = try? JSONSerialization.data(withJSONObject: ["UserKeyMapping": m])
    return data.flatMap { String(data: $0, encoding: .utf8) } ?? #"{"UserKeyMapping":[]}"#
  }
}

enum BuiltIn {
  static func services() -> [IOHIDServiceClient] {
    (IOHIDEventSystemClientCopyServices(hid) as? [IOHIDServiceClient]) ?? []
  }
  static func product(_ s: IOHIDServiceClient) -> String { IOHIDServiceClientCopyProperty(s, "Product" as CFString) as? String ?? "" }
  private(set) static var hid = IOHIDEventSystemClientCreateSimpleClient(kCFAllocatorDefault)
  /// A client never learns about devices that connect later, and the shared ones always do: after a restart of the
  /// Mac, after sleep, whenever the other Mac comes back. Call this before looking for them, always from one thread.
  static func refresh() { hid = IOHIDEventSystemClientCreateSimpleClient(kCFAllocatorDefault) }
  static var keyboard: IOHIDServiceClient? {
    services().first { product($0).contains("Internal Keyboard") && IOHIDServiceClientConformsTo($0, 1, 6) != 0 }
  }
  /// False on a desktop Mac, where there is nothing to turn off.
  static var exists: Bool { keyboard != nil }

  // MARK: keyboard
  private static func setKeys(_ m: KeyMap.Pairs) -> Bool { keyboard.map { KeyMap.set(m, on: $0) } ?? false }
  /// Remembers the user's own key mapping so that it comes back exactly as it was.
  private static func rememberKeys() {
    guard let keyboard else { return }
    let current = KeyMap.current(of: keyboard)
    if !KeyMap.isNothing(current) { UserDefaults.standard.set(current, forKey: "savedKeyMapping") }
  }

  // MARK: trackpad
  private typealias Device = UnsafeMutableRawPointer
  private static let framework = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_NOW)
  private static func symbol<T>(_ name: String, _ type: T.Type) -> T? { dlsym(framework, name).map { unsafeBitCast($0, to: type) } }
  private static let create = symbol("MTDeviceCreateDefault", (@convention(c) () -> Device?).self)
  private static let isBuiltIn = symbol("MTDeviceIsBuiltIn", (@convention(c) (Device) -> Bool).self)
  private static let setParser = symbol("MTDeviceSetParserEnabled", (@convention(c) (Device, Bool) -> Int32).self)
  private static let getParser = symbol("MTDeviceGetParserEnabled", (@convention(c) (Device, UnsafeMutablePointer<Bool>) -> Int32).self)
  private static var device: Device?
  static var trackpadEnabled: Bool? {
    for _ in 0..<2 {
      if device == nil, let d = create?(), isBuiltIn?(d) == true { device = d }
      var on = true
      if let device, getParser?(device, &on) == 0 { return on }
      device = nil   // stale after sleep, look it up again
    }
    return nil
  }
  private static func setTrackpad(_ on: Bool) -> Bool {
    guard let current = trackpadEnabled, let device else { return false }
    return current == on || (setParser?(device, on) == 0 && trackpadEnabled == on)
  }

  // MARK: both
  static var isOff: Bool { UserDefaults.standard.bool(forKey: "builtInOff") }
  static func turnOff() {
    if !isOff { rememberKeys() }
    UserDefaults.standard.set(true, forKey: "builtInOff"); CFPreferencesAppSynchronize(kCFPreferencesCurrentApplication)
    // Without the permission macOS accepts the mapping but ignores it, so report what really happens.
    let keys = setKeys(KeyMap.nothing) && IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted, pad = setTrackpad(false)
    log.notice("built-in OFF, keyboard: \(keys, privacy: .public), trackpad: \(pad, privacy: .public)")
  }
  static func turnOn(_ why: String) {
    guard isOff else { return }
    let saved = UserDefaults.standard.array(forKey: "savedKeyMapping") as? KeyMap.Pairs ?? []
    let keys = setKeys(saved), pad = setTrackpad(true)
    if keys && pad { UserDefaults.standard.set(false, forKey: "builtInOff"); CFPreferencesAppSynchronize(kCFPreferencesCurrentApplication) }
    log.notice("built-in on (\(why, privacy: .public)), keyboard: \(keys, privacy: .public), trackpad: \(pad, privacy: .public)")
  }
  /// The system may bring either of them back by itself, for example after the lid was closed.
  static func keepOff(refreshKeys: Bool) {
    if trackpadEnabled != false { _ = setTrackpad(false) }
    if refreshKeys { _ = setKeys(KeyMap.nothing) }
  }
}

/// The child process: turns the devices off and on as the situation changes.
enum BuiltInHelper {
  private static var state = BuiltInGuard(), used = false, off = false, refreshed = 0.0
  private static var shared = Set<UInt64>(), sharedPresent = false, sharedKeyboard = false, sources: [DispatchSourceProtocol] = []
  private static let copyHID = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGEventCopyIOHIDEvent").map { unsafeBitCast($0, to: (@convention(c) (CGEvent) -> Unmanaged<AnyObject>?).self) }
  private static let senderID = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "IOHIDEventGetSenderID").map { unsafeBitCast($0, to: (@convention(c) (AnyObject) -> UInt64).self) }

  /// Universal Control shows the other Mac's devices as services whose names start with "V-".
  /// The mouse is enough: the keyboard always comes along with it, but its service may appear much later,
  /// after a restart of the Mac even minutes after the mouse.
  private static func scan() {
    BuiltIn.refresh()
    var ids = Set<UInt64>(), keyboard = false, pointer = false
    for s in BuiltIn.services() {
      let name = BuiltIn.product(s)
      guard name.hasPrefix("V-"), !name.contains("Automouse") else { continue }
      if let id = (IOHIDServiceClientGetRegistryID(s) as? NSNumber)?.uint64Value { ids.insert(id) }
      if IOHIDServiceClientConformsTo(s, 1, 6) != 0 { keyboard = true }
      if IOHIDServiceClientConformsTo(s, 1, 2) != 0 { pointer = true }
    }
    if pointer != sharedPresent || keyboard != sharedKeyboard { log.notice("shared mouse: \(pointer, privacy: .public), keyboard: \(keyboard, privacy: .public)") }
    shared = ids; sharedPresent = pointer; sharedKeyboard = keyboard
  }
  private static var locked: Bool { (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool ?? false }
  private static var waitingSince: Double?
  private static func somethingHeld(_ now: Double) -> Bool {
    let keys = Set((0..<128).filter { $0 != 57 && CGEventSource.keyState(.hidSystemState, key: CGKeyCode($0)) })
    let button = [CGMouseButton.left, .right, .center].contains { CGEventSource.buttonState(.hidSystemState, button: $0) }
    guard !keys.isEmpty || button else { waitingSince = nil; return false }
    if waitingSince == nil { waitingSince = now }
    let wait = Held.shouldWait(keys: keys, button: button, sinceKeyDown: CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: .keyDown), waited: now - waitingSince!)
    if !wait { waitingSince = nil; log.notice("something looks held down but isn't, going on") }
    return wait
  }
  private static func evaluate() {
    CFPreferencesAppSynchronize(kCFPreferencesCurrentApplication)
    let idle = CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: CGEventType(rawValue: ~0)!)
    let solo = Mode.current == .solo, locked = locked
    let block = state.shouldBlock(solo: solo, sharedPresent: sharedPresent, locked: locked, sharedUsed: used, idle: idle)
    used = false
    let now = ProcessInfo.processInfo.systemUptime
    if block, !off {
      if somethingHeld(now) { used = true; return }
      BuiltIn.turnOff(); off = true; refreshed = now
    } else if !block, off {
      BuiltIn.turnOn(!solo ? "mode changed" : locked ? "screen locked" : !sharedPresent ? "shared devices gone" : "idle"); off = false
    } else if off {
      let due = now - refreshed > 60; if due { refreshed = now }
      BuiltIn.keepOff(refreshKeys: due)
    } else if BuiltIn.isOff { BuiltIn.turnOn("retry") }
  }
  private static func reset(_ why: String) {
    state.reset(); used = false
    if off { BuiltIn.turnOn(why); off = false }
  }
  private static func finish(_ why: String) -> Never { BuiltIn.turnOn(why); exit(0) }

  static func main() -> Never {
    // One at a time: a new helper waits until the old one has put everything back.
    let lock = open(NSString(string: "~/Library/Caches/\(bundleID).lock").expandingTildeInPath, O_CREAT | O_RDWR, 0o600)
    flock(lock, LOCK_EX)
    let parent = getppid(); if parent == 1 { exit(0) }
    let app = NSApplication.shared; app.setActivationPolicy(.prohibited)
    for s in [SIGTERM, SIGINT, SIGHUP] {
      signal(s, SIG_IGN)
      let source = DispatchSource.makeSignalSource(signal: s, queue: .main)
      source.setEventHandler { finish("stopped") }; source.resume(); sources.append(source)
    }
    let gone = DispatchSource.makeProcessSource(identifier: parent, eventMask: .exit, queue: .main)
    gone.setEventHandler { finish("app quit") }; gone.resume(); sources.append(gone)

    BuiltIn.turnOn("start")   // in case the last run was killed
    scan()
    NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged, .leftMouseUp, .scrollWheel]) { e in
      guard !used, let c = e.cgEvent, let h = copyHID?(c)?.takeRetainedValue(), let id = senderID?(h), shared.contains(id) else { return }
      used = true; if !off { evaluate() }
    }
    let workspace = NSWorkspace.shared.notificationCenter
    for n in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification, NSWorkspace.sessionDidResignActiveNotification] {
      workspace.addObserver(forName: n, object: nil, queue: .main) { _ in reset("wake or user switch") }
    }
    DistributedNotificationCenter.default().addObserver(forName: .init("com.apple.screenIsLocked"), object: nil, queue: .main) { _ in reset("screen locked") }
    var seconds = 0
    Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
      seconds += 1; if Mode.current == .solo && seconds % 2 == 0 { scan() }
      evaluate()
    }
    app.run(); exit(0)
  }
}
