// Takes everything this Mac would play and hands it over instead. Needs macOS 14.2 and the
// "System Audio Recording" permission.
import AVFoundation
import CoreAudio
import Foundation

enum SoundPermission {
  enum Answer { case yes, no, notAsked }
  private static let tcc = dlopen("/System/Library/PrivateFrameworks/TCC.framework/TCC", RTLD_NOW)
  private static func symbol<T>(_ name: String, _ type: T.Type) -> T? { dlsym(tcc, name).map { unsafeBitCast($0, to: type) } }
  private static let service = "kTCCServiceAudioCapture" as CFString
  /// macOS has no public way to ask. Without the answer it hands over silence and the sound would just be gone.
  static var answer: Answer {
    guard let ask = symbol("TCCAccessPreflight", (@convention(c) (CFString, CFDictionary?) -> Int).self) else { return .yes }
    switch ask(service, nil) { case 0: return .yes; case 1: return .no; default: return .notAsked }
  }
  static func request(_ done: @escaping (Bool) -> Void) {
    typealias Done = @convention(block) (Bool) -> Void
    guard let ask = symbol("TCCAccessRequest", (@convention(c) (CFString, CFDictionary?, @escaping Done) -> Void).self) else { return done(true) }
    ask(service, nil, done)
  }
}

/// The few words of Core Audio we need.
enum HAL {
  static let system = AudioObjectID(kAudioObjectSystemObject)
  static func address(_ what: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
    AudioObjectPropertyAddress(mSelector: what, mScope: scope, mElement: kAudioObjectPropertyElementMain)
  }
  static func get<T>(_ object: AudioObjectID, _ what: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal, as empty: T) -> T? {
    var a = address(what, scope), size = UInt32(MemoryLayout<T>.size), value = empty
    return withUnsafeMutableBytes(of: &value) { AudioObjectGetPropertyData(object, &a, 0, nil, &size, $0.baseAddress!) } == noErr ? value : nil
  }
  static func list(_ object: AudioObjectID, _ what: AudioObjectPropertySelector) -> [AudioObjectID] {
    var a = address(what), size: UInt32 = 0
    guard AudioObjectGetPropertyDataSize(object, &a, 0, nil, &size) == noErr, size > 0 else { return [] }
    var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
    return AudioObjectGetPropertyData(object, &a, 0, nil, &size, &ids) == noErr ? Array(ids.prefix(Int(size) / MemoryLayout<AudioObjectID>.size)) : []
  }
  static var ownProcess: AudioObjectID? {
    var a = address(kAudioHardwarePropertyTranslatePIDToProcessObject), pid = getpid(), id = AudioObjectID(0), size = UInt32(MemoryLayout<AudioObjectID>.size)
    guard AudioObjectGetPropertyData(system, &a, UInt32(MemoryLayout<pid_t>.size), &pid, &size, &id) == noErr, id != 0 else { return nil }
    return id
  }
  static var output: AudioObjectID { HAL.get(system, kAudioHardwarePropertyDefaultOutputDevice, as: AudioObjectID(0)) ?? 0 }

  /// Calls back until it is let go.
  final class Watch {
    private final class Box { let queue: DispatchQueue, call: () -> Void; init(_ q: DispatchQueue, _ c: @escaping () -> Void) { queue = q; call = c } }
    private static let heard: AudioObjectPropertyListenerProc = { _, _, _, context in
      let box = Unmanaged<Box>.fromOpaque(context!).takeUnretainedValue(); box.queue.async(execute: box.call); return noErr
    }
    private let object: AudioObjectID, box: Unmanaged<Box>
    private var what: AudioObjectPropertyAddress
    init(_ object: AudioObjectID, _ what: AudioObjectPropertyAddress, on queue: DispatchQueue, _ call: @escaping () -> Void) {
      self.object = object; self.what = what; box = .passRetained(Box(queue, call))
      AudioObjectAddPropertyListener(object, &self.what, Self.heard, box.toOpaque())
    }
    deinit {
      AudioObjectRemovePropertyListener(object, &what, Self.heard, box.toOpaque())
      let box = box; DispatchQueue.global().asyncAfter(deadline: .now() + 5) { box.release() }   // a last call may still be on its way
    }
  }
}

/// While it is open, this Mac's own speakers are silent. Closing it, quitting or a crash gives them the sound back.
@available(macOS 14.2, *)
final class SystemSound {
  enum Failure: Error { case tap(OSStatus), format, device(OSStatus) }
  /// Messages for the other Mac, ready to be sent.
  private let send: (Data) -> Void
  private let queue: DispatchQueue, io = DispatchQueue(label: "sound-tap", qos: .userInteractive)
  private var tap = AudioObjectID(0), device = AudioObjectID(0), proc: AudioDeviceIOProcID?, running = false
  private var watches: [HAL.Watch] = [], processes: [AudioObjectID: HAL.Watch] = [:], quiet: DispatchWorkItem?
  private let lock = NSLock(); private var _volume: Float = 1
  private var volume: Float { get { lock.withLock { _volume } } set { lock.withLock { _volume = newValue } } }

  /// `changed` means that the output of this Mac is a different one now, so open it again.
  init(queue: DispatchQueue, changed: @escaping () -> Void, send: @escaping (Data) -> Void) throws {
    self.queue = queue; self.send = send
    // Everything but us: this Mac may be playing the sound of the other one at the same time.
    let what = CATapDescription(stereoGlobalTapButExcludeProcesses: HAL.ownProcess.map { [$0] } ?? [])
    what.name = "Universal Self-Control"; what.isPrivate = true; what.muteBehavior = .muted
    var status = AudioHardwareCreateProcessTap(what, &tap)
    guard status == noErr else { throw Failure.tap(status) }
    do {
      guard var layout = HAL.get(tap, kAudioTapPropertyFormat, as: AudioStreamBasicDescription()), let from = AVAudioFormat(streamDescription: &layout),
            let to = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: SoundLink.rate, channels: 2, interleaved: true), let converter = AVAudioConverter(from: from, to: to) else { throw Failure.format }
      let parts: [String: Any] = [
        kAudioAggregateDeviceNameKey: "Universal Self-Control", kAudioAggregateDeviceUIDKey: UUID().uuidString,
        kAudioAggregateDeviceIsPrivateKey: true, kAudioAggregateDeviceIsStackedKey: false, kAudioAggregateDeviceSubDeviceListKey: [Any](),
        kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: what.uuid.uuidString, kAudioSubTapDriftCompensationKey: false]],
      ]
      status = AudioHardwareCreateAggregateDevice(parts as CFDictionary, &device)
      guard status == noErr else { throw Failure.device(status) }
      status = AudioDeviceCreateIOProcIDWithBlock(&proc, device, io) { [weak self] _, input, _, _, _ in self?.pass(input, from, to, converter) }
      guard status == noErr, proc != nil else { throw Failure.device(status) }
      log.notice("sound out: tap open, \(from.sampleRate, privacy: .public) Hz, \(from.channelCount, privacy: .public) channels")
    } catch { close(); throw error }

    let output = HAL.output
    let readVolume = { [weak self] in
      let muted = HAL.get(output, kAudioDevicePropertyMute, kAudioObjectPropertyScopeOutput, as: UInt32(0)) ?? 0
      let v = HAL.get(output, kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioObjectPropertyScopeOutput, as: Float32(1)) ?? 1
      self?.volume = muted != 0 ? 0 : v * v   // closer to how loudness feels
    }
    watches = [HAL.Watch(HAL.system, HAL.address(kAudioHardwarePropertyDefaultOutputDevice), on: queue, changed),
               HAL.Watch(output, HAL.address(kAudioDevicePropertyNominalSampleRate), on: queue, changed),
               HAL.Watch(output, HAL.address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioObjectPropertyScopeOutput), on: queue, readVolume),
               HAL.Watch(output, HAL.address(kAudioDevicePropertyMute, kAudioObjectPropertyScopeOutput), on: queue, readVolume),
               HAL.Watch(HAL.system, HAL.address(kAudioHardwarePropertyProcessObjectList), on: queue) { [weak self] in self?.lookAtProcesses() }]
    readVolume(); lookAtProcesses()
  }
  deinit { close() }
  func close() {
    watches = []; processes = [:]; quiet?.cancel()
    if let proc { AudioDeviceStop(device, proc); AudioDeviceDestroyIOProcID(device, proc) }
    proc = nil; running = false
    if device != 0 { AudioHardwareDestroyAggregateDevice(device); device = 0 }
    if tap != 0 { AudioHardwareDestroyProcessTap(tap); tap = 0 }
  }

  // MARK: only while something plays, otherwise this Mac would never go to sleep
  private func lookAtProcesses() {
    let now = HAL.list(HAL.system, kAudioHardwarePropertyProcessObjectList), own = HAL.ownProcess
    for gone in Set(processes.keys).subtracting(now) { processes[gone] = nil }
    for id in now where processes[id] == nil && id != own {
      processes[id] = HAL.Watch(id, HAL.address(kAudioProcessPropertyIsRunningOutput), on: queue) { [weak self] in self?.startOrStop() }
    }
    startOrStop()
  }
  private func startOrStop() {
    guard let proc else { return }
    if processes.keys.contains(where: { HAL.get($0, kAudioProcessPropertyIsRunningOutput, as: UInt32(0)) == 1 }) {
      quiet?.cancel(); quiet = nil
      if !running { let status = AudioDeviceStart(device, proc); running = status == noErr; log.notice("sound out: started, \(status, privacy: .public)") }
    } else if running, quiet == nil {
      let work = DispatchWorkItem { [weak self] in
        guard let self, let proc = self.proc else { return }
        AudioDeviceStop(self.device, proc); self.running = false; self.quiet = nil
        self.send(SoundLink.message(frames: 0, volume: 0, samples: nil)); log.notice("sound out: nothing plays")
      }
      quiet = work; queue.asyncAfter(deadline: .now() + 3, execute: work)
    }
  }
  private func pass(_ input: UnsafePointer<AudioBufferList>, _ from: AVAudioFormat, _ to: AVAudioFormat, _ converter: AVAudioConverter) {
    guard let sound = AVAudioPCMBuffer(pcmFormat: from, bufferListNoCopy: input, deallocator: nil), sound.frameLength > 0,
          let out = AVAudioPCMBuffer(pcmFormat: to, frameCapacity: AVAudioFrameCount(Double(sound.frameLength) * to.sampleRate / from.sampleRate) + 32) else { return }
    var given = false
    converter.convert(to: out, error: nil) { _, status in
      status.pointee = given ? .noDataNow : .haveData; defer { given = true }
      return given ? nil : sound
    }
    guard let samples = out.int16ChannelData?[0] else { return }
    let v = volume
    for at in stride(from: 0, to: Int(out.frameLength), by: SoundLink.maxFrames) {
      send(SoundLink.message(frames: min(SoundLink.maxFrames, Int(out.frameLength) - at), volume: v, samples: samples + 2 * at))
    }
  }
}
