<p align="center"><img src="assets/hero.svg" alt="Bez aplikace kurzor uteče na druhý Mac, s ní se zastaví u okraje" width="860"></p>

<p align="center">
  <a href="README.md">English</a> · <b>Čeština</b>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-13%2B-000?logo=apple" alt="macOS 13 nebo novější">
  <img src="https://img.shields.io/badge/Swift-bez%20z%C3%A1vislost%C3%AD-F05138?logo=swift&logoColor=white" alt="Swift, bez závislostí">
  <img src="https://img.shields.io/badge/licence-MIT-3fb950" alt="Licence MIT">
</p>

# Tvůj kurzor nemá žádné sebeovládání. Teď už ano.

**Aplikace do horní lišty macOS, která udrží klávesnici a myš z Univerzálního ovládání na Macu, který si vybereš.**

Univerzální ovládání je kouzelné přesně do chvíle, kdy přejedeš křížek okna a myš je najednou na **druhém Macu**. Pak zavadíš o trackpad a odejde i klávesnice.

**Universal Self-Control** je na to malý přepínač. Vybereš Mac a klávesnice s myší na něm zůstanou.

| Režim | Co dělá |
|---|---|
| ↔️ **Volně** | Univerzální ovládání jako obvykle. |
| 🔒 **Jen tento Mac** | Kurzor se zastaví těsně před okrajem, takže nepřejede. Dotek vlastního trackpadu nebo klávesnice MacBooku ho ale pořád pošle zpátky, a na to je další režim. |
| 🔇 **Jen tento Mac, bez jeho klávesnice a trackpadu** | Totéž a klávesnice s trackpadem MacBooku přestanou reagovat. Klidně si o ně opři ruce, knížku nebo kočku. |
| 👋 **Jen druhý Mac** | Vypne na tomto Macu Univerzální ovládání, dokud nepřepneš zpátky. |

## Instalace

**[Stáhni si aplikaci](https://github.com/Thominho/universal-self-control/releases/latest)**, rozbal ji, přetáhni do Aplikací a otevři. Je podepsaná a ověřená Applem, pro čipy Apple i Intel.

<details>
<summary><b>Nebo si ji sestav</b> během pár vteřin</summary>

Potřebuješ nástroje pro příkazový řádek od Applu (`xcode-select --install`).

```bash
git clone https://github.com/Thominho/universal-self-control.git
cd universal-self-control
./install.sh --lang cs
```

Vlastní sestavení musíš po každé aktualizaci znovu povolit ve Zpřístupnění, protože macOS věří jen té jedné konkrétní verzi. Stažená aplikace tohle nepotřebuje.

</details>

Potom:

1. V horní liště klikni na šipky a vyber **Jen tento Mac**.
2. Až si macOS řekne o **Zpřístupnění**, povol ho. Bez něj aplikace nemůže kurzor zastavit.
3. Líbí se ti to? Ve stejné nabídce zaškrtni **Spouštět při přihlášení**.

Máš druhý Mac nahoře nebo dole? Strany, které se mají hlídat, vybereš v **Hlídané okraje**. Levá a pravá jsou zapnuté předem.

Aplikace je po instalaci anglicky. Češtinu zapneš v nabídce **Language**, nebo při sestavení přes `--lang cs`.

## Jedna aplikace místo čtyř

Klávesnice a myš k PC s sebou na Macu nesou pár dalších drobných otrav a na každou bývá zvláštní aplikace nebo skript. Tady jsou všechny v jedné nabídce. Dokud si něco nezapneš, je to vypnuté, takže si vyber jen to, co chceš:

| Volba | Co dělá |
|---|---|
| **Obrátit kolečko myši** | Kolečko má vlastní směr a trackpad posouvá dál přirozeně. Magic Mouse se posouvá jako trackpad, takže se nezmění. |
| **Klávesnice → Prohodit Ctrl a Cmd** | Ctrl+C a Ctrl+V fungují tak, jak to znáš z PC. Zvlášť pro vestavěnou a sdílenou klávesnici, protože z druhého Macu můžou klávesy přicházet už prohozené. |
| **Klávesnice → Alt+Tab** | Přepíná aplikace jako ⌘Tab, nebo otevře aplikaci [AltTab](https://alt-tab-macos.netlify.app), pokud ji používáš. |

Řešíš už něco z toho jinou aplikací? Nejdřív to v ní vypni, jinak se obě navzájem vyruší.

## Co nebylo vidět na první pohled

**Proč prostě nezahodit události z trackpadu?** Přesně to dělala první verze. Vypadala dokonale: nic se nehýbalo, nic se nepsalo. A jeden dotek stejně vrátil sdílenou myš na druhý Mac.

Univerzální ovládání totiž neposlouchá tam, kde aplikace. Sedí níž, hned za každým zařízením, a dotek vestavěného zařízení pro něj znamená „člověk je tady, vrať ovládání“. Než aplikace stihne událost zahodit, je rozhodnuto.

Tahle aplikace proto jde ještě níž:

- **Trackpad:** vypne se zpracování gest a ovladač ho hlásí jako vypnutý.
- **Klávesnice:** každá klávesa se ve vlastním filtru klávesnice namapuje na nic, a ten běží *před* filtrem Univerzálního ovládání. Tvoje vlastní nastavení přes `hidutil` si aplikace pamatuje a vrátí ho.
- **Kurzor:** přechod spouští proužek široký 1 bod. Aplikace drží kurzor 4 body od něj.

## „Počkat, ty mi vypneš klávesnici?“

Jen v tom jednom režimu a s tím, že ti ji zase vrátí. Klávesnice a trackpad MacBooku se zapnou, když:

- vybereš jiný režim nebo aplikaci ukončíš,
- zamkneš obrazovku nebo se Mac probudí,
- se sdílená klávesnice a myš odpojí,
- 15 minut na nic nesáhneš,
- aplikace spadne, protože si toho všimne samostatný pomocný proces.

Znovu se vypnou, až pohneš *sdílenou* myší. Restart nic z toho nepřežije a zapínacího tlačítka se aplikace nikdy nedotkne.

## Aktualizace

Stažená aplikace se udržuje aktuální sama. Když tu vyjde nová verze, stáhne ji, nainstaluje a spustí se znovu, jakmile na klávesnici ani myš půl minuty nikdo nesáhne. Nastavení i povolení ve Zpřístupnění zůstanou.

Nainstaluje jen novější verzi téhle aplikace, kterou podepsal stejný vývojář a schválil Apple. Vypnout to nebo zkontrolovat hned můžeš v nabídce **Aktualizace**.

- **Verze 1.0.0** se ještě sama aktualizovat neumí. Jednou si [stáhni aktuální](https://github.com/Thominho/universal-self-control/releases/latest) a dál už to půjde samo.
- **Sestavuješ si ji ze zdrojového kódu?** Spusť `git pull && ./install.sh`. Vlastní sestavení aplikace nikdy nepřepíše.

## Soukromí

- **Jediný dotaz na GitHub, nic víc.** Aplikace se ho po spuštění a pak každých šest hodin zeptá, která verze je nejnovější. O tobě ani o tvém Macu nic neposílá, GitHub jen vidí tvou IP adresu, stejně jako když otevřeš jeho stránku. Když zrušíš **Aktualizace → Aktualizovat automaticky**, na síť nesahá vůbec. Žádná analytika.
- **Nečte, co píšeš.** Po instalaci aplikace sleduje jen pohyb myši a klávesy MacBooku vypíná, nečte je. Když si zapneš **Alt+Tab**, stisky kláves přes aplikaci procházejí: hledá v nich Alt a Tab, všechno ostatní pošle dál a nic neukládá. Kód je v [`Sources/AltTab.swift`](Sources/AltTab.swift).
- Kód přečteš u jedné kávy. A klidně to udělej: [`Sources`](Sources).

## Dobré vědět

- **Vyzkoušené** je to zatím na jedné sestavě: MacBook Pro s čipem Apple a macOS 26.6, externí monitor a Mac mini. Mělo by to běžet na macOS 13 a novějším včetně Intelu, ale to ještě nikdo nepotvrdil. Nejméně vyzkoušený je režim *Jen druhý Mac* a *Prohodit Ctrl a Cmd* ještě nikdo nezkusil na skutečné klávesnici. [Napiš, jak to dopadlo](https://github.com/Thominho/universal-self-control/issues).
- Na trackpad používá neveřejné funkce macOS, takže tenhle režim může aktualizace systému rozbít. Ze stejného důvodu nemůže být v App Storu.

<details>
<summary><b>Něco nefunguje?</b></summary>

- **Kurzor pořád utíká.** Zkontroluj, že je v *Hlídané okraje* zaškrtnutá strana, kde je druhý Mac, a že v nabídce není *Zatím nefunguje: povolit Zpřístupnění*.
- **Zpřístupnění je zapnuté, ale nic se neděje.** Odeber aplikaci ze seznamu tlačítkem minus a vyber režim znovu.
- **Klávesnice MacBooku se nevrátila.** Zamkni obrazovku. Když to nepomůže, restartuj: nastavení restart nepřežije.
- **Co aplikace zrovna dělá:**

```bash
/usr/bin/log stream --predicate 'subsystem == "io.github.thominho.universal-self-control"'
```

</details>

## Odinstalace

Zruš zaškrtnutí **Spouštět při přihlášení**, aplikaci v její nabídce ukonči a přesuň do koše. Nebo to nech na skriptu z tohoto repozitáře:

```bash
./uninstall.sh
```

Odebere aplikaci, její nastavení i povolení, vrátí Ctrl a Cmd na místo, a pokud aplikace vypnula Univerzální ovládání, zase ho zapne.

## Přidej svůj jazyk

Angličtina a čeština už tu jsou. Všechny texty jsou v [`Sources/Strings.swift`](Sources/Strings.swift), takže nový jazyk je jeden krátký pull request.

## Mohlo by se ti hodit i toto

**[Finder Address Bar](https://github.com/Thominho/finder-address-bar/blob/main/README.cs.md)** přidá do Finderu adresní řádek, do kterého můžeš psát, jako v Průzkumníku Windows. Napíšeš nebo vložíš cestu, stiskneš Enter a jsi tam.

---

Jestli ti to ušetřilo jednu cestu na špatný Mac, dej ⭐, ať to najde i někdo další.

<sub>Licence MIT. Projekt nesouvisí se společností Apple. Universal Control, Mac a macOS jsou ochranné známky Apple Inc.</sub>
