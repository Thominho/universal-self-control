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
  case title, free, here, solo, away, builtInOff, builtInWaiting, emergency, reconnect, reconnecting, reconnectFailed
  case needsPermission, reverseWheel, keyboard, swapKeys, onBuiltIn, onShared, altTab, altTabOff, altTabCmd, altTabCtrl, edges, left, right, top, bottom, language, openAtLogin
  case sound, soundOn, soundHere, soundElsewhere, soundForget, soundAllow, soundCode, soundIn, soundConnecting, soundNoAnswer, soundWrongCode, soundPermission, soundFailed
  case codeTitle, codeHelp, copy, newCode, addTitle, addHelp, searching, codeHint, connect, badCode
  case updates, updateAuto, updateNow, upToDate, updated, updateFailed, cancel, quit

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
    case .reconnect: (en, cs) = ("Reconnect the Macs (restarts Wi-Fi)", "Obnovit spojení (restartuje Wi-Fi)")
    case .reconnecting: (en, cs) = ("Reconnecting…", "Obnovuju spojení…")
    case .reconnectFailed: (en, cs) = ("macOS didn't turn Wi-Fi off. Turn it off and on again in the menu bar yourself.", "macOS Wi-Fi nevypnul. Vypni ji a zase zapni nahoře v liště.")
    case .needsPermission: (en, cs) = ("Not working yet: allow Accessibility…", "Zatím nefunguje: povolit Zpřístupnění…")
    case .reverseWheel: (en, cs) = ("Reverse the mouse wheel", "Obrátit kolečko myši")
    case .keyboard: (en, cs) = ("Keyboard", "Klávesnice")
    case .swapKeys: (en, cs) = ("Swap Ctrl and Cmd", "Prohodit Ctrl a Cmd")
    case .onBuiltIn: (en, cs) = ("On the built-in keyboard", "Na vestavěné klávesnici")
    case .onShared: (en, cs) = ("On the shared keyboard", "Na sdílené klávesnici")
    case .altTab: (en, cs) = ("Alt+Tab", "Alt+Tab")
    case .altTabOff: (en, cs) = ("Leave it alone", "Neměnit")
    case .altTabCmd: (en, cs) = ("Switches apps, like ⌘Tab", "Přepíná aplikace jako ⌘Tab")
    case .altTabCtrl: (en, cs) = ("Opens the AltTab app (⌃Tab)", "Otevře aplikaci AltTab (⌃Tab)")
    case .edges: (en, cs) = ("Guarded edges", "Hlídané okraje")
    case .left: (en, cs) = ("Left", "Vlevo")
    case .right: (en, cs) = ("Right", "Vpravo")
    case .top: (en, cs) = ("Top", "Nahoře")
    case .bottom: (en, cs) = ("Bottom", "Dole")
    case .language: (en, cs) = ("Language", "Jazyk")
    case .openAtLogin: (en, cs) = ("Open at login", "Spouštět při přihlášení")
    case .sound: (en, cs) = ("Sound", "Zvuk")
    case .soundOn: (en, cs) = ("Play this Mac's sound on", "Kde hrát zvuk tohoto Macu")
    case .soundHere: (en, cs) = ("This Mac", "Tento Mac")
    case .soundElsewhere: (en, cs) = ("Another Mac…", "Jiný Mac…")
    case .soundForget: (en, cs) = ("Forget paired Macs", "Zapomenout spárované Macy")
    case .soundAllow: (en, cs) = ("Let my other Mac play here", "Dovolit druhému Macu hrát tady")
    case .soundCode: (en, cs) = ("Pairing code…", "Párovací kód…")
    case .soundIn: (en, cs) = ("Playing the other Mac's sound", "Hraje zvuk druhého Macu")
    case .soundConnecting: (en, cs) = ("Connecting…", "Připojuju…")
    case .soundNoAnswer: (en, cs) = ("No answer, playing here for now", "Neodpovídá, zatím se hraje tady")
    case .soundWrongCode: (en, cs) = ("The pairing code doesn't match, add the Mac again", "Párovací kód nesedí, přidej Mac znovu")
    case .soundPermission: (en, cs) = ("Not working yet: allow System Audio Recording…", "Zatím nefunguje: povolit nahrávání zvuku systému…")
    case .soundFailed: (en, cs) = ("macOS didn't hand over the sound, playing here", "macOS zvuk nepředal, hraje se tady")
    case .codeTitle: (en, cs) = ("Pairing code of this Mac", "Párovací kód tohoto Macu")
    case .codeHelp: (en, cs) = ("On the other Mac pick Sound, Another Mac… and enter this code. Only a Mac that knows it can play here.", "Na druhém Macu vyber Zvuk, Jiný Mac… a zadej tenhle kód. Hrát tady může jen Mac, který ho zná.")
    case .copy: (en, cs) = ("Copy", "Kopírovat")
    case .newCode: (en, cs) = ("New code", "Nový kód")
    case .addTitle: (en, cs) = ("Play this Mac's sound on another one", "Hrát zvuk tohoto Macu na jiném")
    case .addHelp: (en, cs) = ("Turn on Sound, Let my other Mac play here in this app on that Mac first. The pairing code is in the same menu.", "Na tom druhém Macu nejdřív v téhle aplikaci zapni Zvuk, Dovolit druhému Macu hrát tady. Ve stejné nabídce je i párovací kód.")
    case .searching: (en, cs) = ("Searching…", "Hledám…")
    case .codeHint: (en, cs) = ("Pairing code", "Párovací kód")
    case .connect: (en, cs) = ("Connect", "Připojit")
    case .badCode: (en, cs) = ("That isn't a pairing code. It has 16 letters and digits.", "Tohle není párovací kód. Má 16 písmen a číslic.")
    case .updates: (en, cs) = ("Updates", "Aktualizace")
    case .updateAuto: (en, cs) = ("Update automatically", "Aktualizovat automaticky")
    case .updateNow: (en, cs) = ("Check now…", "Zkontrolovat teď…")
    case .upToDate: (en, cs) = ("You have the latest version.", "Máš nejnovější verzi.")
    case .updated: (en, cs) = ("Updated. The app will restart now.", "Aktualizováno. Aplikace se teď spustí znovu.")
    case .updateFailed: (en, cs) = ("The update didn't work. Open the download page?", "Aktualizace se nepovedla. Otevřít stránku ke stažení?")
    case .cancel: (en, cs) = ("Cancel", "Zrušit")
    case .quit: (en, cs) = ("Quit", "Ukončit")
    }
    return language == .cs ? cs : en
  }
  var localized: String { text(in: .current) }
}
