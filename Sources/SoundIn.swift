// The Mac with the headphones: waits for the other Mac and plays what it sends.
import AudioToolbox
import Foundation
import Network

final class SoundIn {
  static let shared = SoundIn()
  static var allowed: Bool {
    get { UserDefaults.standard.bool(forKey: "soundAllowed") }
    set { UserDefaults.standard.set(newValue, forKey: "soundAllowed") }
  }
  static var code: String {
    if let c = UserDefaults.standard.string(forKey: "soundCode").flatMap(PairingCode.read) { return c }
    return newCode()
  }
  @discardableResult static func newCode() -> String {
    let c = PairingCode.random(); UserDefaults.standard.set(c, forKey: "soundCode"); return c
  }

  private let queue = DispatchQueue(label: "sound-in", qos: .userInteractive)
  private var listener: NWListener?, waiting: [NWConnection] = [], current: NWConnection?
  private let speaker = Speaker()
  private var lastSound = DispatchTime(uptimeNanoseconds: 0), timer: DispatchSourceTimer?, gaps = 0
  /// The name other Macs see. Only for the main thread.
  private(set) var name: String?
  var isPlaying: Bool { queue.sync { speaker.isOn } }

  /// Starts or stops listening. Also call it after the code has changed: it throws out whoever is connected.
  func apply() {
    let on = Self.allowed, code = on ? Self.code : ""
    queue.async { [self] in
      listener?.cancel(); listener = nil; waiting.forEach { $0.cancel() }; waiting = []; drop()
      if on { listen(code) }
    }
  }
  private func listen(_ code: String) {
    guard let l = try? NWListener(using: SoundLink.parameters(code: code)) else { return }
    l.service = NWListener.Service(type: SoundLink.service)
    l.serviceRegistrationUpdateHandler = { change in
      if case let .add(.service(name, _, _, _)) = change { DispatchQueue.main.async { self.name = name } }
    }
    l.stateUpdateHandler = { [weak self, weak l] state in
      switch state {
      case .ready: log.notice("sound in: waiting for the other Mac")
      case let .failed(error):
        log.error("sound in: \(error.localizedDescription, privacy: .public)")
        self?.queue.asyncAfter(deadline: .now() + 5) { if let self, let l, self.listener === l { self.listen(code) } }
      default: break
      }
    }
    l.newConnectionHandler = { [weak self] c in self?.greet(c) }
    listener = l; l.start(queue: queue)
  }
  /// A stranger gets five seconds to prove that it knows the code. The newest Mac that does, plays.
  private func greet(_ c: NWConnection) {
    guard waiting.count < 8 else { c.cancel(); return }
    waiting.append(c)
    c.stateUpdateHandler = { [weak self, weak c] state in
      guard let self, let c else { return }
      switch state {
      case .ready:
        self.waiting.removeAll { $0 === c }; self.drop(); self.current = c
        log.notice("sound in: the other Mac is connected"); self.startTicking(); self.next(c)
      case .failed, .cancelled, .waiting:
        self.waiting.removeAll { $0 === c }; c.cancel(); if self.current === c { self.drop() }
      default: break
      }
    }
    c.start(queue: queue)
    queue.asyncAfter(deadline: .now() + 5) { [weak self, weak c] in if let self, let c, self.waiting.contains(where: { $0 === c }) { c.cancel() } }
  }
  private func drop() {
    guard let c = current else { return }
    current = nil; c.cancel(); timer?.cancel(); timer = nil; speaker.buffer.pause(); speaker.stop()
    log.notice("sound in: the other Mac is gone, gaps: \(self.speaker.buffer.gaps, privacy: .public)")
  }
  private func next(_ c: NWConnection) {
    c.receive(minimumIncompleteLength: 4, maximumLength: 4) { [weak self] data, _, _, _ in
      guard let self, self.current === c else { return }
      guard let data, let (frames, volume) = SoundLink.header(data) else { self.drop(); return }
      guard frames > 0 else { self.speaker.buffer.pause(); self.next(c); return }
      c.receive(minimumIncompleteLength: frames * 4, maximumLength: frames * 4) { [weak self] sound, _, _, _ in
        guard let self, self.current === c else { return }
        guard let sound, sound.count == frames * 4 else { self.drop(); return }
        [UInt8](sound).withUnsafeBytes { self.speaker.buffer.write($0.bindMemory(to: Int16.self).baseAddress!, frames: frames, volume: volume) }
        self.play(); self.next(c)
      }
    }
  }
  /// The speaker runs only while something comes in, otherwise this Mac would never go to sleep.
  private func play() { lastSound = .now(); if !speaker.isOn { _ = speaker.start() } }
  private func startTicking() {
    let t = DispatchSource.makeTimerSource(queue: queue); timer = t
    t.schedule(deadline: .now(), repeating: 1)
    t.setEventHandler { [weak self] in
      guard let self else { return }
      self.current?.send(content: Data([1]), completion: .contentProcessed { _ in })
      let b = self.speaker.buffer
      if b.gaps != self.gaps { self.gaps = b.gaps; log.notice("sound in: gaps so far: \(b.gaps, privacy: .public), keeping \(Int(b.target / 48), privacy: .public) ms ready") }
      if self.speaker.isOn, DispatchTime.now().uptimeNanoseconds - self.lastSound.uptimeNanoseconds > 5_000_000_000 { self.speaker.stop() }
    }
    t.resume()
  }
}

/// Plays the buffer on whatever output is chosen in System Settings, and follows it when it changes.
final class Speaker {
  let buffer = SoundBuffer()
  private var unit: AudioUnit?
  private(set) var isOn = false

  func start() -> Bool {
    if unit == nil { unit = make() }
    guard let unit, AudioOutputUnitStart(unit) == noErr else { log.error("sound in: no output"); return false }
    isOn = true; return true
  }
  func stop() { if let unit { AudioOutputUnitStop(unit) }; isOn = false }

  private func make() -> AudioUnit? {
    var what = AudioComponentDescription(componentType: kAudioUnitType_Output, componentSubType: kAudioUnitSubType_DefaultOutput, componentManufacturer: kAudioUnitManufacturer_Apple, componentFlags: 0, componentFlagsMask: 0)
    var made: AudioUnit?
    guard let component = AudioComponentFindNext(nil, &what), AudioComponentInstanceNew(component, &made) == noErr, let made else { return nil }
    var format = AudioStreamBasicDescription(mSampleRate: SoundLink.rate, mFormatID: kAudioFormatLinearPCM, mFormatFlags: kAudioFormatFlagsNativeFloatPacked | kAudioFormatFlagIsNonInterleaved,
                                             mBytesPerPacket: 4, mFramesPerPacket: 1, mBytesPerFrame: 4, mChannelsPerFrame: 2, mBitsPerChannel: 32, mReserved: 0)
    var source = AURenderCallbackStruct(inputProc: { context, _, _, _, frames, out in
      let buffers = UnsafeMutableAudioBufferListPointer(out!)
      guard buffers.count >= 2, let l = buffers[0].mData, let r = buffers[1].mData else { return noErr }
      Unmanaged<SoundBuffer>.fromOpaque(context).takeUnretainedValue()
        .read(l.assumingMemoryBound(to: Float.self), r.assumingMemoryBound(to: Float.self), frames: Int(frames))
      return noErr
    }, inputProcRefCon: Unmanaged.passUnretained(buffer).toOpaque())
    guard AudioUnitSetProperty(made, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Input, 0, &format, UInt32(MemoryLayout.size(ofValue: format))) == noErr,
          AudioUnitSetProperty(made, kAudioUnitProperty_SetRenderCallback, kAudioUnitScope_Input, 0, &source, UInt32(MemoryLayout.size(ofValue: source))) == noErr,
          AudioUnitInitialize(made) == noErr else { AudioComponentInstanceDispose(made); return nil }
    return made
  }
}
