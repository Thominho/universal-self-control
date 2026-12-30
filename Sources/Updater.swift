// Keeps the app current from this project's GitHub releases: look, download, check, swap, restart.
// It asks GitHub which release is the latest and sends nothing about you or your Mac.
// A copy built from source is left alone: macOS would take away its permission after every swap.
import Cocoa
import Security

enum Updater {
  enum Failure: Error { case noRelease, download, notThisApp, otherDeveloper, notNotarized, folderNotWritable, builtFromSource }
  private static let releases = "https://github.com/Thominho/universal-self-control/releases"
  private static let web = URLSession(configuration: .ephemeral)   // no cookies, no cache

  static var automatic: Bool {
    get { UserDefaults.standard.object(forKey: "autoUpdate") as? Bool ?? true }
    set { UserDefaults.standard.set(newValue, forKey: "autoUpdate") }
  }
  static var version: String { version(of: .main) ?? "0" }
  private static func version(of b: Bundle) -> String? { b.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String }
  static let canUpdate = (try? ownDeveloper()) != nil

  // MARK: what counts as an update
  static func number(fromTag tag: String) -> String? {
    tag.range(of: #"^v[0-9]{1,4}(\.[0-9]{1,4}){1,3}$"#, options: .regularExpression) == nil ? nil : String(tag.dropFirst())
  }
  static func isNewer(_ a: String, than b: String) -> Bool { a.compare(b, options: .numeric) == .orderedDescending }

  /// How macOS recognizes this app: its identifier and the developer who signed it.
  private static func ownDeveloper() throws -> SecRequirement {
    var code: SecStaticCode?, info: CFDictionary?, requirement: SecRequirement?
    guard SecStaticCodeCreateWithPath(Bundle.main.bundleURL as CFURL, [], &code) == errSecSuccess, let code,
          SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
          (info as? [CFString: Any])?[kSecCodeInfoTeamIdentifier] != nil,
          SecCodeCopyDesignatedRequirement(code, [], &requirement) == errSecSuccess, let requirement else { throw Failure.builtFromSource }
    return requirement
  }
  /// Only this app, in exactly this version, signed by the same developer and notarized by Apple.
  static func check(_ app: URL, is expected: String) throws {
    guard let b = Bundle(url: app), b.bundleIdentifier == bundleID, version(of: b) == expected else { throw Failure.notThisApp }
    var code: SecStaticCode?
    let flags = SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSCheckNestedCode | kSecCSStrictValidate)
    guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code,
          SecStaticCodeCheckValidity(code, flags, try ownDeveloper()) == errSecSuccess else { throw Failure.otherDeveloper }
    guard run("/usr/sbin/spctl", ["--assess", "--type", "execute", app.path]) == 0 else { throw Failure.notNotarized }
  }

  // MARK: getting it
  /// `releases/latest` redirects to `releases/tag/v1.2.3`.
  private static func latest() async throws -> String {
    var ask = URLRequest(url: URL(string: releases + "/latest")!); ask.httpMethod = "HEAD"
    let (_, answer) = try await web.data(for: ask)
    guard let u = answer.url, u.path.contains("/releases/tag/"), let v = number(fromTag: u.lastPathComponent) else { throw Failure.noRelease }
    return v
  }
  /// Swaps the app for a newer one, if there is one. Returns its version.
  static func install() async throws -> String? {
    guard canUpdate else { throw Failure.builtFromSource }
    let new = try await latest(), me = Bundle.main.bundleURL, files = FileManager.default
    guard isNewer(new, than: version) else { return nil }
    guard files.isWritableFile(atPath: me.deletingLastPathComponent().path) else { throw Failure.folderNotWritable }
    let (zip, answer) = try await web.download(from: URL(string: "\(releases)/download/v\(new)/Universal-Self-Control-\(new).zip")!)
    defer { try? files.removeItem(at: zip) }
    guard (answer as? HTTPURLResponse)?.statusCode == 200 else { throw Failure.download }
    let folder = try files.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: me, create: true)
    defer { try? files.removeItem(at: folder) }
    guard run("/usr/bin/ditto", ["-x", "-k", zip.path, folder.path]) == 0 else { throw Failure.download }
    let app = folder.appendingPathComponent("Universal Self-Control.app")
    try check(app, is: new)
    _ = try files.replaceItemAt(me, withItemAt: app)
    return new
  }

  // MARK: when
  private static var busy = false, failures = 0, regular: Timer?, retry: Timer?

  /// Shortly after the start and every six hours. Without a connection it tries again in 1, 5, 15, 30 and 60 minutes.
  static func start() {
    guard canUpdate else { return }
    DispatchQueue.main.asyncAfter(deadline: .now() + 15) { if automatic { look() } }
    regular = Timer.scheduledTimer(withTimeInterval: 6 * 3600, repeats: true) { _ in if automatic { look() } }
  }
  /// `done` is for a check asked for in the menu. An automatic one stays quiet.
  static func look(done: ((Result<String?, Error>) -> Void)? = nil) {
    guard !busy else { return }
    busy = true; retry?.invalidate(); retry = nil
    Task { @MainActor in
      do {
        let new = try await install()
        failures = 0; done?(.success(new))
        guard let new else { log.notice("update: \(version, privacy: .public) is the latest"); busy = false; return }
        log.notice("update: \(new, privacy: .public) installed, restarting when nobody is typing"); restart(now: done != nil)
      } catch {
        log.error("update: \(String(describing: error), privacy: .public)"); busy = false; done?(.failure(error))
        guard automatic, error is URLError else { return }
        let minutes = [1.0, 5, 15, 30, 60][min(failures, 4)]; failures += 1
        retry = Timer.scheduledTimer(withTimeInterval: minutes * 60, repeats: false) { _ in if automatic { look() } }
      }
    }
  }
  /// The built-in keyboard comes back for a few seconds during a restart, so wait until hands are off.
  private static func restart(now: Bool) {
    let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
    let sound = SoundOut.shared.state == .there || SoundIn.shared.isPlaying   // it would jump back to the speakers for a moment
    guard now || idle > 30 && !sound else { DispatchQueue.main.asyncAfter(deadline: .now() + 10) { restart(now: false) }; return }
    run("/usr/bin/open", ["-n", Bundle.main.bundlePath]); exit(0)
  }
}
