// Every word the user sees. To add a language, add a case and fill in its column.
import Foundation

enum Language: String, CaseIterable {
  case en, cs
  var name: String { self == .cs ? "Čeština" : "English" }
  static var current: Language {
    get { Language(rawValue: UserDefaults.standard.string(forKey: "language") ?? "") ?? .en }
    set { UserDefaults.standard.set(newValue.rawValue, forKey: "language") }
  }
}

enum Text: CaseIterable {
  case title, free, here, solo, away, builtInOff, builtInWaiting, emergency
  case needsPermission, edges, left, right, top, bottom, language, openAtLogin, quit

  func text(in language: Language) -> String {
    let (en, cs): (String, String)
    switch self {
    case .title: (en, cs) = ("Shared keyboard and mouse", "Sdílená klávesnice a myš")
    case .free: (en, cs) = ("Roam freely", "Volně")
    case .here: (en, cs) = ("This Mac only", "Jen tento Mac")
    case .solo: (en, cs) = ("This Mac only, built-in keyboard and trackpad off", "Jen tento Mac, bez jeho klávesnice a trackpadu")
    case .away: (en, cs) = ("Other Mac only", "Jen druhý Mac")
    case .builtInOff: (en, cs) = ("Built-in keyboard and trackpad: off", "Vestavěná klávesnice a trackpad: vypnuté")
    case .builtInWaiting: (en, cs) = ("Move the shared mouse to turn them off", "Vypnou se, až pohneš sdílenou myší")
    case .emergency: (en, cs) = ("Need them back? Lock the screen", "Potřebuješ je zpátky? Zamkni obrazovku")
    case .needsPermission: (en, cs) = ("Not working yet: allow Accessibility…", "Zatím nefunguje: povolit Zpřístupnění…")
    case .edges: (en, cs) = ("Guarded edges", "Hlídané okraje")
    case .left: (en, cs) = ("Left", "Vlevo")
    case .right: (en, cs) = ("Right", "Vpravo")
    case .top: (en, cs) = ("Top", "Nahoře")
    case .bottom: (en, cs) = ("Bottom", "Dole")
    case .language: (en, cs) = ("Language", "Jazyk")
    case .openAtLogin: (en, cs) = ("Open at login", "Spouštět při přihlášení")
    case .quit: (en, cs) = ("Quit", "Ukončit")
    }
    return language == .cs ? cs : en
  }
  var localized: String { text(in: .current) }
}
