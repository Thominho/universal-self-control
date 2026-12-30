// The Mac without the headphones: connects to the other one and sends it this Mac's sound.
import Foundation
import Network

final class SoundOut {
  enum State { case here, connecting, there, noAnswer, wrongCode, notAllowed, failed }
  static let shared = SoundOut()
  static var isPossible: Bool { if #available(macOS 14.2, *) { return true } else { return false } }

  /// Paired Macs, name and code.
  static var macs: [String: String] {
    get { UserDefaults.standard.dictionary(forKey: "soundMacs") as? [String: String] ?? [:] }
    set { UserDefaults.standard.set(newValue, forKey: "soundMacs") }
  }
  /// Where the sound goes. Nil is this Mac.
  static var chosen: String? {
    get { UserDefaults.standard.string(forKey: "soundTarget").flatMap { macs[$0] == nil ? nil : $0 } }
    set { UserDefaults.standard.set(newValue, forKey: "soundTarget") }
  }

  /// Only for the main thread.
  private(set) var state = State.here
  private let queue = DispatchQueue(label: "sound-out", qos: .userInitiated)
  private var target: (name: String, code: String)?, connection: NWConnection?, capture: AnyObject?, tries = 0, heard = DispatchTime.now(), giveUp: DispatchWorkItem?, retry: DispatchWorkItem?
  private let lock = NSLock(); private var line: NWConnection?, unsent = 0

  func apply() {
    let name = Self.chosen, code = name.flatMap { Self.macs[$0] }
    queue.async { [self] in
      hangUp(); stopCapture(); tries = 0; target = nil
      guard Self.isPossible, let name, let code else { report(.here); return }
      target = (name, code); report(.connecting); connect()
    }
  }
  private func report(_ s: State) {
    DispatchQueue.main.async { if self.state != s { self.state = s; log.notice("sound out: \(String(describing: s), privacy: .public)") } }
  }

  // MARK: the line
  private func connect() {
    guard let target else { return }
    let c = NWConnection(to: .service(name: target.name, type: SoundLink.service, domain: "local.", interface: nil), using: SoundLink.parameters(code: target.code))
    connection = c
    c.stateUpdateHandler = { [weak self, weak c] state in
      guard let self, let c, self.connection === c else { return }
      switch state {
      case .ready: self.connected(c)
      case .waiting(.tls), .failed(.tls): self.hangUp(); self.stopCapture(); self.report(.wrongCode)
      case .waiting, .failed: self.lost()
      default: break
      }
    }
    c.start(queue: queue)
    queue.asyncAfter(deadline: .now() + 6) { [weak self, weak c] in if let self, let c, self.connection === c, c.state != .ready { self.lost() } }
  }
  private func connected(_ c: NWConnection) {
    tries = 0; giveUp?.cancel(); giveUp = nil
    heard = .now(); hear(c); checkLater(c)
    lock.withLock { line = c; unsent = 0 }
    if capture != nil { report(.there) } else { startCapture() }
  }
  private func hear(_ c: NWConnection) {
    c.receive(minimumIncompleteLength: 1, maximumLength: 64) { [weak self] data, _, end, _ in
      guard let self, self.connection === c else { return }
      if data == nil || end { self.lost() } else { self.heard = .now(); self.hear(c) }
    }
  }
  /// Asleep, frozen or out of reach: a connection alone would notice only after minutes.
  private func checkLater(_ c: NWConnection) {
    queue.asyncAfter(deadline: .now() + 1) { [weak self] in
      guard let self, self.connection === c else { return }
      if DispatchTime.now().uptimeNanoseconds - self.heard.uptimeNanoseconds > 4_000_000_000 { self.lost() } else { self.checkLater(c) }
    }
  }
  private func hangUp() {
    retry?.cancel(); retry = nil; giveUp?.cancel(); giveUp = nil
    lock.withLock { line = nil }
    let c = connection; connection = nil; c?.cancel()
  }
  /// A short dropout stays silent. After ten seconds this Mac plays by itself again, and keeps trying.
  private func lost() {
    let ticking = giveUp; giveUp = nil   // the ten seconds run from the first failure
    hangUp(); report(capture == nil ? .noAnswer : .connecting)
    if capture != nil {
      giveUp = ticking ?? DispatchWorkItem { [weak self] in self?.stopCapture(); self?.report(.noAnswer); self?.giveUp = nil }
      if ticking == nil { queue.asyncAfter(deadline: .now() + 10, execute: giveUp!) }
    }
    let again = DispatchWorkItem { [weak self] in self?.connect() }
    retry = again; tries += 1
    queue.asyncAfter(deadline: .now() + .seconds(min(tries * 2, 20)), execute: again)
  }
  /// Called for every piece of sound, about a hundred times a second.
  private func send(_ data: Data) {
    let c: NWConnection? = lock.withLock {
      guard let line, unsent < 60_000 else { return nil }   // 0.3 s behind: skip rather than pile up
      unsent += data.count; return line
    }
    c?.send(content: data, completion: .contentProcessed { [weak self] _ in
      if let self { self.lock.withLock { self.unsent = max(0, self.unsent - data.count) } }
    })
  }

  // MARK: the sound
  private func startCapture() {
    guard #available(macOS 14.2, *) else { return }
    switch SoundPermission.answer {
    case .no: hangUp(); report(.notAllowed)
    case .notAsked:
      report(.notAllowed)
      SoundPermission.request { [weak self] yes in self?.queue.async { if yes, let self, self.connection?.state == .ready { self.startCapture() } else { self?.hangUp() } } }
    case .yes:
      do {
        capture = try SystemSound(queue: queue, changed: { [weak self] in self?.outputChanged() }, send: { [weak self] in self?.send($0) })
        report(.there)
      } catch { log.error("sound out: \(String(describing: error), privacy: .public)"); hangUp(); report(.failed) }
    }
  }
  private func stopCapture() {
    if #available(macOS 14.2, *) { (capture as? SystemSound)?.close() }
    capture = nil
  }
  /// Another output or another sample rate. It often changes a few times in a row.
  private var changing: DispatchWorkItem?
  private func outputChanged() {
    changing?.cancel()
    let work = DispatchWorkItem { [weak self] in
      guard let self, self.capture != nil else { return }
      self.stopCapture(); if self.connection?.state == .ready { self.startCapture() }
    }
    changing = work; queue.asyncAfter(deadline: .now() + 0.5, execute: work)
  }
}
