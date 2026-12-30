// What both ends of the sound link share: the pairing code, the encryption and the buffer.
//
// AirPlay could carry the sound too, but a Mac that receives AirPlay leaves Universal Control at
// that very moment. So the sound travels over a plain connection of our own.
import CryptoKit
import Foundation
import Network
import os

/// Made by the Mac that plays, typed in on the Mac that sends. 80 random bits, so it can't be guessed.
enum PairingCode {
  static let letters = Array("0123456789ABCDEFGHJKMNPQRSTVWXYZ")   // no I, L, O and U
  static func random() -> String { String((0..<16).map { _ in letters.randomElement()! }) }
  /// Accepts any case, spaces and dashes, and letters that look like digits.
  static func read(_ typed: String) -> String? {
    let clean = typed.uppercased().filter { !$0.isWhitespace && $0 != "-" }.map { $0 == "O" ? "0" : $0 == "I" || $0 == "L" ? "1" : $0 }
    return clean.count == 16 && clean.allSatisfy(letters.contains) ? String(clean) : nil
  }
  static func pretty(_ code: String) -> String {
    stride(from: 0, to: code.count, by: 4).map { String(code.dropFirst($0).prefix(4)) }.joined(separator: "-")
  }
}

/// TLS with the pairing code as the key: no code, no connection, and nobody on the network can listen in.
/// Then messages of `frames` and `volume`, 2 bytes each, and that many frames of 16-bit stereo. No frames: a pause.
/// The other way goes one byte a second, a sign of life.
enum SoundLink {
  static let service = "_uselfcontrol._tcp", rate = 48000.0, maxFrames = 4096

  static func parameters(code: String) -> NWParameters {
    let tls = NWProtocolTLS.Options(), options = tls.securityProtocolOptions
    let key = SHA256.hash(data: Data("universal-self-control sound 1 \(code)".utf8)).withUnsafeBytes { DispatchData(bytes: $0) }
    let name = Data("universal-self-control".utf8).withUnsafeBytes { DispatchData(bytes: $0) }
    sec_protocol_options_add_pre_shared_key(options, key as __DispatchData, name as __DispatchData)
    sec_protocol_options_append_tls_ciphersuite(options, tls_ciphersuite_t(rawValue: UInt16(TLS_PSK_WITH_AES_128_GCM_SHA256))!)
    sec_protocol_options_set_min_tls_protocol_version(options, .TLSv12)
    sec_protocol_options_set_max_tls_protocol_version(options, .TLSv12)
    let tcp = NWProtocolTCP.Options()
    tcp.noDelay = true; tcp.connectionTimeout = 5;
    tcp.enableKeepalive = true; tcp.keepaliveIdle = 3; tcp.keepaliveInterval = 2; tcp.keepaliveCount = 3
    let p = NWParameters(tls: tls, tcp: tcp); p.serviceClass = .interactiveVoice
    return p
  }
  static func message(frames: Int, volume: Float, samples: UnsafePointer<Int16>?) -> Data {
    let v = UInt16(max(0, min(1, volume)) * 65535)
    var d = Data(capacity: 4 + frames * 4)
    d.append(contentsOf: [UInt8(frames & 255), UInt8(frames >> 8), UInt8(v & 255), UInt8(v >> 8)])
    if let samples, frames > 0 { d.append(UnsafeRawBufferPointer(start: samples, count: frames * 4).bindMemory(to: UInt8.self)) }
    return d
  }
  static func header(_ d: Data) -> (frames: Int, volume: Float)? {
    let b = [UInt8](d); guard b.count == 4 else { return nil }
    let frames = Int(b[0]) | Int(b[1]) << 8
    return frames > maxFrames ? nil : (frames, Float(Int(b[2]) | Int(b[3]) << 8) / 65535)
  }
}

/// Evens out the network. It also bends the speed by a hair, which nobody hears, because the clocks
/// of two Macs never agree and the sound would slowly run away from one of them.
final class SoundBuffer {
  static let start = 3840.0, most = 14400.0   // 80 and 300 ms
  private static let size = 1 << 16
  private let left = UnsafeMutablePointer<Float>.allocate(capacity: size), right = UnsafeMutablePointer<Float>.allocate(capacity: size)
  private let lock = OSAllocatedUnfairLock()
  private var written = 0, position = 0.0, playing = false, paused = true, volume: Float = 0
  private(set) var target = start, level = 0.0, gaps = 0

  init() { left.initialize(repeating: 0, count: Self.size); right.initialize(repeating: 0, count: Self.size) }
  deinit { left.deallocate(); right.deallocate() }

  func pause() { lock.withLockUnchecked { paused = true } }
  func write(_ samples: UnsafePointer<Int16>, frames: Int, volume new: Float) {
    lock.withLockUnchecked {
      if paused && !playing { target = Self.start; volume = new }
      paused = false
      let step = (new - volume) / Float(max(frames, 1))   // no click when the volume changes
      for i in 0..<frames {
        volume += step
        let at = (written + i) & (Self.size - 1)
        left[at] = Float(samples[2 * i]) / 32768 * volume; right[at] = Float(samples[2 * i + 1]) / 32768 * volume
      }
      volume = new; written += frames
      // Too far behind after a hiccup: skip ahead rather than stay late for good.
      if Double(written) - position > target + 12000 { position = Double(written) - target; level = target }
    }
  }
  func read(_ outLeft: UnsafeMutablePointer<Float>, _ outRight: UnsafeMutablePointer<Float>, frames: Int) {
    lock.withLockUnchecked {
      var i = 0
      if !playing && Double(written) - position >= target { playing = true; position = Double(written) - target; level = target }
      if playing {
        level += (Double(written) - position - level) * 0.01
        let speed = 1 + max(-0.002, min(0.002, (level - target) / target * 0.01))
        while i < frames {
          let n = Int(position), t = Float(position - Double(n))
          guard n + 2 < written else {
            playing = false
            if !paused { gaps += 1; target = min(target * 1.4, Self.most) }   // the network needs more room
            break
          }
          outLeft[i] = Self.between(left, n, t); outRight[i] = Self.between(right, n, t)
          position += speed; i += 1
        }
      }
      while i < frames { outLeft[i] = 0; outRight[i] = 0; i += 1 }
    }
  }
  /// The value between two samples, on a smooth curve through their neighbours.
  private static func between(_ s: UnsafeMutablePointer<Float>, _ n: Int, _ t: Float) -> Float {
    let a = s[(n - 1) & (size - 1)], b = s[n & (size - 1)], c = s[(n + 1) & (size - 1)], d = s[(n + 2) & (size - 1)]
    let m = (c - a) / 2, k = (d - b) / 2
    return b + t * (m + t * (3 * (c - b) - 2 * m - k + t * (2 * (b - c) + m + k)))
  }
}
