<p align="center"><img src="assets/hero.svg" alt="The cursor slips to the other Mac without the app and stops at the edge with it" width="860"></p>

<p align="center">
  <b>English</b> · <a href="README.cs.md">Čeština</a>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-13%2B-000?logo=apple" alt="macOS 13 or later">
  <img src="https://img.shields.io/badge/Swift-no%20dependencies-F05138?logo=swift&logoColor=white" alt="Swift, no dependencies">
  <img src="https://img.shields.io/badge/license-MIT-3fb950" alt="MIT license">
</p>

# Your cursor has no self-control. Now it does.

**A macOS menu bar app that keeps your Universal Control keyboard and mouse on the Mac you choose.**

Universal Control is magic, right up to the moment you overshoot a close button and your mouse is on **the other Mac**. Then you bump the trackpad, and your keyboard leaves too.

**Universal Self-Control** is a tiny switch for that. Pick a Mac, and your keyboard and mouse stay there.

| Mode | What it does |
|---|---|
| ↔️ **Roam freely** | Plain Universal Control. |
| 🔒 **This Mac only** | The cursor stops just short of the edge, so it can't slip over. Touching the MacBook's own trackpad or keys still sends it back, which is what the next mode is for. |
| 🔇 **This Mac only, built-in keyboard and trackpad off** | The same, and your MacBook's own keyboard and trackpad go dead. Rest your hands, a book or a cat on it. |
| 👋 **Other Mac only** | Turns Universal Control off on this Mac until you switch back. |

## Install

**[Download the app](https://github.com/Thominho/universal-self-control/releases/latest)**, unzip it, drag it to Applications and open it. It is signed and notarized by Apple, for Apple silicon and Intel.

<details>
<summary><b>Or build it yourself</b> in a few seconds</summary>

You need Apple's command line tools (`xcode-select --install`).

```bash
git clone https://github.com/Thominho/universal-self-control.git
cd universal-self-control
./install.sh
```

A home-made build has to be allowed in Accessibility again after every update, because macOS trusts only that exact build. The download doesn't have this problem.

</details>

Then:

1. Click the arrows in the menu bar and pick **This Mac only**.
2. Allow **Accessibility** when macOS asks. That is what lets an app stop a cursor.
3. Like it? Tick **Open at login** in the same menu.

Is the other Mac above or below? Choose the sides to guard under **Guarded edges**. Left and right are on by default.

## One app instead of five

A desk with two Macs and a keyboard made for a PC brings a few more small annoyances, and each usually needs its own app or script. They are all in the same menu. Everything is off until you turn it on, so pick only what you want:

| Option | What it does |
|---|---|
| **Reverse the mouse wheel** | The wheel gets its own direction and the trackpad keeps natural scrolling. A Magic Mouse scrolls like a trackpad, so it stays as it is. |
| **Keyboard → Swap Ctrl and Cmd** | Ctrl+C and Ctrl+V work the way PC hands expect. Separately for the built-in and the shared keyboard, because keys from the other Mac may already arrive swapped. |
| **Keyboard → Alt+Tab** | Switches apps like ⌘Tab, or opens the [AltTab](https://alt-tab-macos.netlify.app) app if you use it. |
| **Sound → Another Mac…** | Plays this Mac's sound on the other one, so [one pair of headphones](#one-pair-of-headphones-two-macs) serves both. |

Already using another app for the same thing? Turn it off there first, or the two will cancel each other out.

## One pair of headphones, two Macs

Your headphones are plugged into one Mac and you want to hear the other. AirPlay can do that. But the moment a Mac starts receiving AirPlay, macOS throws it out of Universal Control, and your shared keyboard and mouse are gone.

So this app sends the sound itself. Install it on both Macs, then:

1. On the Mac **with the headphones**, turn on **Sound → Let my other Mac play here**. It shows a pairing code.
2. On the **other** one, pick **Sound → Another Mac…**, choose the first Mac and enter the code. Allow **System Audio Recording** and **Local Network** when macOS asks.

From then on, it is one click in the same menu. Good to know:

- You hear both Macs at once, and each keeps its own volume keys.
- If the other Mac stops answering, the sound comes back to this one after ten seconds.
- There is a delay of 0.1 to 0.3 seconds, depending on your network. Fine for music. In videos you may notice it, and games are better without it.
- The Mac that sends needs macOS 14.2 or later.

## The part that wasn't obvious

**Why not just block the trackpad's events?** That was the first version. It looked perfect: nothing moved, nothing typed. And one touch still threw the shared mouse back to the other Mac.

Universal Control doesn't listen where apps listen. It sits further down, right behind each device, and any touch of a built-in one means "the human is here now, give control back". By the time an app can drop the event, the decision has been made.

So this app goes below it:

- **Trackpad:** its gesture parser is switched off, and the driver reports it as disabled.
- **Keyboard:** every key is mapped to nothing in the keyboard's own filter, which runs *before* the Universal Control one. Your existing `hidutil` mapping is remembered and put back.
- **Cursor:** the hand-off is triggered by a strip 1 point wide. The fence keeps the cursor 4 points away from it.

## "Wait, you turn off my keyboard?"

Only in that one mode, and it is built to give it back. The built-in keyboard and trackpad return when:

- you pick another mode or quit the app,
- you lock the screen, or the Mac wakes up,
- the shared mouse disconnects,
- nothing is touched for 15 minutes,
- the app crashes, because a separate helper process notices.

They go off again only once the *shared* mouse moves. Nothing survives a restart, and the power button is never touched.

## Updates

The download keeps itself current. When a new release comes out here, the app fetches it, installs it and restarts once nobody has touched the keyboard or mouse for half a minute. Your settings and the Accessibility permission stay.

It installs only a newer version of this app that is signed by the same developer and notarized by Apple. Turn it off or check right away under **Updates** in the menu.

- **Version 1.0.0** can't update itself yet. [Download the current one](https://github.com/Thominho/universal-self-control/releases/latest) once, and from then on it's automatic.
- **Built from source?** Run `git pull && ./install.sh`. The app never replaces your own build.

## Privacy

- **One question to GitHub, and nothing else goes to the internet.** The app asks GitHub which release is the latest: when it starts and every six hours. It sends nothing about you or your Mac, though GitHub sees your IP address, like when you open its website. Untick **Updates → Update automatically** and it never does. No analytics.
- **Sound stays between your Macs.** Only if you turn it on, it goes straight from one to the other over your local network, encrypted with the pairing code. Nothing is stored. macOS calls it *recording* because that is the only way to get hold of the sound.
- **It doesn't read what you type.** Out of the box the app listens to mouse movement only, and the built-in keys are turned off, not read. If you turn on **Alt+Tab**, key presses do pass through the app: it looks for Alt and Tab, hands everything else on and stores nothing. The code is in [`Sources/AltTab.swift`](Sources/AltTab.swift).
- It is small enough to read over a coffee. Please do: [`Sources`](Sources).

## Good to know

- **Tested on** one setup so far: an Apple silicon MacBook Pro with macOS 26.6, an external display and a Mac mini. Sound has only gone from the MacBook to the Mac mini. It should run on macOS 13 and later, Intel included, but nobody has confirmed that yet. *Other Mac only* is the least tested mode, and nobody has tried *Swap Ctrl and Cmd* on a real keyboard yet. [Tell us how it went](https://github.com/Thominho/universal-self-control/issues).
- It uses private macOS functions for the trackpad, so a macOS update may break that mode. It also means it can't be in the App Store.

<details>
<summary><b>Something isn't right?</b></summary>

- **The cursor still escapes.** Check that the side facing the other Mac is ticked under *Guarded edges*, and that the menu doesn't say *Not working yet: allow Accessibility*.
- **Accessibility is on but nothing happens.** Remove the app from the list with the minus button, then pick the mode again.
- **The shared mouse stutters.** Pick *Reconnect the Macs* in the menu of the Mac where it stutters. It turns Wi-Fi off and on, so the internet drops for a few seconds if you are on Wi-Fi. It happens after sleep: macOS sometimes brings the direct Wi-Fi link between the Macs up in a slower mode. Shared control uses that link even when both Macs are on a cable.
- **The other Mac is silent.** Turn up the volume on the Mac that sends, its volume keys still count. Then check that it is allowed under *System Settings → Privacy & Security → Screen & System Audio Recording*.
- **The built-in keyboard didn't come back.** Lock the screen. If that doesn't help, restart: the setting doesn't survive it.
- **See what it is doing:**

```bash
/usr/bin/log stream --predicate 'subsystem == "io.github.thominho.universal-self-control"'
```

</details>

## Uninstall

Untick **Open at login**, quit the app from its menu and move it to the Trash. Or let the script from this repository do it:

```bash
./uninstall.sh
```

It removes the app, its settings and its permission, puts Ctrl and Cmd back, and turns Universal Control back on if the app had turned it off.

## Add your language

English and Czech are in. Every word lives in [`Sources/Strings.swift`](Sources/Strings.swift), so a new language is one short pull request.

## You might also find this useful

**[Finder Address Bar](https://github.com/Thominho/finder-address-bar)** gives Finder an address bar you can type into, like in Windows Explorer. Type or paste a path, press Enter, and you're there.

---

If it saved you one trip to the wrong Mac, give it a ⭐ so the next person finds it.

<sub>MIT license. Not affiliated with Apple. Universal Control, Mac and macOS are trademarks of Apple Inc.</sub>
