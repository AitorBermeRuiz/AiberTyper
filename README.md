<a id="top"></a>

<div align="center">

<img width="100%" alt="Aiber Typer banner: a Marcus Aurelius quote types itself, with a typo fixed on the way, while the live WPM, accuracy and time update" src="docs/assets/banner-en.gif" />

<p><strong>Typing practice that lives in your Mac's menu bar or the Windows tray.</strong><br/>
Press <kbd>⌥</kbd> <kbd>⇧</kbd> <kbd>T</kbd> (<kbd>Alt+Shift+T</kbd> on Windows) anywhere, type a quote, see your words per minute and accuracy. Then get back to work.</p>

<p>
<a href="https://github.com/AitorBermeRuiz/AiberTyper/releases"><img src="https://img.shields.io/github/v/release/AitorBermeRuiz/AiberTyper?style=for-the-badge&labelColor=1B1113&color=F497A9" alt="Release"></a>
<a href="https://github.com/AitorBermeRuiz/AiberTyper/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/AitorBermeRuiz/AiberTyper/ci.yml?branch=main&style=for-the-badge&labelColor=1B1113&color=F497A9&label=CI" alt="CI"></a>
<img src="https://img.shields.io/badge/macOS-14%2B-E83A59?style=for-the-badge&labelColor=1B1113" alt="macOS 14 or later">
<img src="https://img.shields.io/badge/Windows-10%20%7C%2011-E83A59?style=for-the-badge&labelColor=1B1113" alt="Windows 10 or 11">
<img src="https://img.shields.io/badge/Swift-no%20dependencies-E83A59?style=for-the-badge&labelColor=1B1113" alt="Swift, no dependencies">
<a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-AA989C?style=for-the-badge&labelColor=1B1113" alt="License: MIT"></a>
</p>

<p>
<a href="#install"><strong>Install</strong></a> &bull;
<a href="#light-by-design"><strong>Light</strong></a> &bull;
<a href="#how-it-works"><strong>How it works</strong></a> &bull;
<a href="#shortcuts"><strong>Shortcuts</strong></a> &bull;
<a href="#your-own-collections"><strong>Your own collections</strong></a> &bull;
<a href="#build-from-source"><strong>Build</strong></a>
</p>

<p><strong>English</strong> &bull; <a href="README.es.md">Español</a></p>

<a href="https://github.com/Gentleman-Programming/gentle-ai"><img width="220" src="https://raw.githubusercontent.com/Gentleman-Programming/gentle-ai/main/docs/assets/brand/built-with-gentle-ai.png" alt="Built with Gentle-AI" /></a>

</div>

---

<!-- The video is a GitHub attachment: a README plays videos uploaded through the web, not files in the repository. -->
<div align="center">
<video src="https://github.com/user-attachments/assets/4eb3bd5d-bddc-4017-ae46-80547b1d3c48" controls width="720"></video>
<br/><sub>The whole app in 57 seconds, with sound. The text on screen is in Spanish.</sub>
</div>

Typing websites want a tab, an account and your attention. **Aiber Typer** is a floating panel one shortcut away: a 30 to 60 second round between two tasks, scored the honest way, and gone with <kbd>Esc</kbd>. No Dock or taskbar icon, no account, no network except the online ranking (on macOS, empty your name to leave it; on Windows it stays off until you type one), and [about 12 MB of memory](#light-by-design) on macOS while it waits.

<div align="center">
<img width="720" alt="A full round in Aiber Typer: the quote is typed in real time, a few typos are corrected, and the results screen shows WPM, a new record and the history chart" src="docs/assets/demo-en.gif" />
<br/><sub>A real round, typed in real time and rendered from the app's own views.</sub>
</div>

## Features

- **One shortcut, anywhere.** <kbd>⌥⇧T</kbd> opens the panel over any app and <kbd>Esc</kbd> sends you back where you were. Change the shortcut in **Ajustes…** (<kbd>⌘,</kbd> on macOS, in the tray menu on Windows).
- **Light.** A native app of a few MB with no dependencies; idle it uses no CPU to speak of, and typing costs about 4 ms of CPU per key. [Benchmarks below](#light-by-design).
- **Rounds sized to you.** Each round picks whole quotes to fill 30 to 60 seconds at your recent speed, so it never drags.
- **Honest score.** WPM counts only correct characters. Accuracy counts every keystroke, even the mistakes you fixed.
- **Types like a real text field.** Accents and dead keys (´ + a → á, ñ) compose as usual, so Spanish is first class.
- **Quotes worth typing.** Six built-in collections in Spanish and English, every themed quote with its source.
- **Your history.** Each finished round is saved locally; the results screen shows whether the round is a record in its language, how you compare to your average, your last 15 rounds, the round's speed over time with its consistency (`Regularidad: 82%`) and any achievement it earned.
- **A daily habit.** The results show your streak of days in a row and today's rounds against a goal of 3, and a dot on the menu bar or tray icon reminds you while today has no round yet.
- **Learns your weak keys.** The app counts which keys and key pairs you miss or hesitate on, tells you why in a short tip, tells you when one stops being weak, and picks quotes that practise them. It also shows your misses by finger and hand.
- **Bring your own texts.** Import any JSON collection and star your favorites.
- **Online ranking.** Your best round in each language and built-in collection joins a public ranking. On macOS you take part from your first round, under a random name such as `RandomUser-3F9A1C2B`; on Windows only once you type a name. Set the name in **Ajustes → Ranking**; a new name shows up with your next round that counts. No account: the app sends the name and a random id of your computer. Without a name, nothing leaves your computer.

<table>
<tr>
<td width="50%"><img alt="Typing view: the current lines in focus, a typo highlighted in crimson, the caret, the quote's source, live WPM and accuracy, and the progress bar" src="docs/assets/typing-en.png" /></td>
<td width="50%"><img alt="Results view: the round's WPM with a NEW RECORD badge, accuracy, time, correct characters, errors, a history bar chart, the round's speed curve with its consistency (Regularidad: 88%), and next to the buttons a 13-day streak and 1 of 3 rounds today" src="docs/assets/results.png" /></td>
</tr>
<tr>
<td align="center"><sub><strong>Type.</strong> Mistakes stay red until you fix them.</sub></td>
<td align="center"><sub><strong>Score.</strong> Records, your average, your trend and your streak.</sub></td>
</tr>
<tr>
<td width="50%"><img alt="Results view with a tip: under the round's numbers and the history chart, a CONSEJO line says P is missed 18% of the time by typing O, the key next to it, and how to fix it" src="docs/assets/tip.png" /></td>
<td width="50%"><img alt="Análisis tab with a key heat map, miss-rate bars by finger, and the first of four tips on a pink-edged card with navigation arrows" src="docs/assets/analysis.png" /></td>
</tr>
<tr>
<td align="center"><sub><strong>Learn.</strong> A tip on what you miss most, under the results.</sub></td>
<td align="center"><sub><strong>Analyze.</strong> Your miss rate on each letter key, and why.</sub></td>
</tr>
</table>

## Light by design

Aiber Typer waits in your menu bar all day, so it is built to cost almost nothing while it waits and little while you type.

- **Native, no dependencies.** Swift and AppKit on macOS, Go and Win32 on Windows: no Electron, no web view, no runtime to install, no network requests except the online ranking.
- **Small.** The macOS app is 6 MB (a 1.9 MB download, Apple silicon and Intel in one); the Windows app is a single 3.7 MB `.exe` (a 1.6 MB download).
- **Nothing built until you need it.** The panel is created the first time you open it, so an app started at login is just its menu bar icon: about 12 MB.
- **No timers at rest.** The live stats tick twice a second only while the panel is on screen and a round has started; the streak dot updates when the day changes, not on a timer.
- **Cheap keystrokes.** A keystroke goes to a small input view of the app's own instead of a hidden text field, and only the line, the stats and the bar that changed are drawn again, and the caret, the progress bar and the ghost are slid by Core Animation: about 4 ms of CPU per key on macOS and 3 ms on Windows, measured on the CI machines.

**macOS**, measured with [`src/mac/bench.sh`](src/mac/bench/main.swift) on an M2 with a 120 Hz screen (mean of 4 runs), before and after the v0.6.0 rework of the typing path:

| | Before | v0.6.0 |
|---|---:|---:|
| Memory, idle before the first open | 27.5 MB | **11.7 MB** |
| Memory, idle after a round | 30.6 MB | **27.0 MB** |
| Memory peak | 34.4 MB | **30.8 MB** |
| CPU typing a round at 80 WPM (% of one core) | 15.4 % | **6.0 %** |
| Wakeups per second while typing | 67.2 | **14.8** |
| Energy while typing | 62.5 mW | **11.1 mW** |
| CPU time to launch | 161 ms | **77 ms** |
| CPU time of the first open (the panel is built then, once) | 41 ms | 86 ms |

After v0.6.0, the line being typed, the live stats and the bar moved to layers of their own, outside SwiftUI. That is not measured on the M2 yet. On GitHub's macOS 26 runners, old and new build on the same machine with the same text (mean of 7 runs), typing went **from 4.9 % to 2.7 % CPU**, the app's GPU time from about 180 ms per round to none, and memory after a round from 22.7 to 21.0 MB.

**Windows**, measured by the CI `windows` job on a GitHub `windows-latest` runner with `src/windows/bench` (one run, animations on): 0.01 % CPU idle and hidden, 1.8 % typing a round at 80 WPM (0.2 ms per frame on average), 0.6 % while you pause and only the ghost moves, 20 MB of private memory with the panel hidden after a round, 29 MB after the import dialog has loaded the system file picker.

These numbers are guarded, not just measured once: the [CI](.github/workflows/ci.yml) `bench` (macOS) and `windows` jobs fail any change that goes over **1 % CPU and 5 wakeups/s idle, 20 % CPU typing, or 50 MB of memory**.

## Install

### macOS

In Terminal (macOS 14 Sonoma or later):

```sh
curl -fsSL https://raw.githubusercontent.com/AitorBermeRuiz/AiberTyper/main/install/install.sh | bash
```

It downloads the latest release to Applications and opens it. Run it again to update.

The first time, the panel opens by itself with a welcome line that names your shortcut. After that, press <kbd>⌥⇧T</kbd>. The app lives in the menu bar (the Aiber logo icon), not in the Dock. To have it start by itself, tick **Abrir al iniciar sesión** under **Inicio** in **Ajustes…** (<kbd>⌘,</kbd>); untick it there to stop it.

<details>
<summary><b>With Homebrew</b></summary>

```sh
brew trust --cask aitorbermeruiz/tap/aibertyper
brew install --cask aitorbermeruiz/tap/aibertyper
```

Homebrew 6 and later load casks from third-party taps only after you trust them, once. If you installed it before as `aitortyper`, `brew update` moves it to `aibertyper`, and your history, collections and settings carry over.

</details>

<details>
<summary><b>By hand</b></summary>

Download `AiberTyper-<version>.zip` from [Releases](https://github.com/AitorBermeRuiz/AiberTyper/releases), unzip it and move `AiberTyper.app` to Applications. Builds are not notarized by Apple yet, so an app downloaded with a browser needs this once before it opens (the script and Homebrew do it for you):

```sh
xattr -dr com.apple.quarantine /Applications/AiberTyper.app
```

</details>

### Windows

In PowerShell (Windows 10 or 11), with no administrator rights:

```powershell
irm https://raw.githubusercontent.com/AitorBermeRuiz/AiberTyper/main/install/install.ps1 | iex
```

It installs the latest release for your user only, in `%LOCALAPPDATA%\Programs\AiberTyper`, adds **Aiber Typer** to the Start menu and opens it. Run it again to update.

The first time, the panel opens by itself with a welcome line that names your shortcut. After that, press <kbd>Alt+Shift+T</kbd>. The app lives in the notification area (the tray), not in the taskbar; Windows may tuck its icon under the <kbd>^</kbd> arrow. To have it start by itself, tick **Abrir al iniciar sesión** under **Inicio** in **Ajustes…**, in its tray menu; untick it there to stop it. If you had put a shortcut to it in `shell:startup`, as earlier versions of this page said, delete that shortcut, or the app is started twice.

<details>
<summary><b>Uninstall, by hand</b></summary>

- Uninstall (your history and collections stay): `& ([scriptblock]::Create((irm https://raw.githubusercontent.com/AitorBermeRuiz/AiberTyper/main/install/install.ps1))) -Uninstall`
- By hand: download `AiberTyper-<version>-windows-x64.zip` from [Releases](https://github.com/AitorBermeRuiz/AiberTyper/releases), unzip it anywhere and run `AiberTyper.exe`. It is not signed yet, so SmartScreen may warn about a file from a browser: **More info** → **Run anyway**. Smart App Control (Windows 11) blocks unsigned apps with no way to run them anyway.
- It is a 64-bit (x64) app of about 4 MB with nothing else to install. Windows 11 on ARM runs it through its x64 emulation.

</details>

> [!TIP]
> On macOS the text uses SF Mono and the interface SF Pro Rounded, nothing to install. On Windows the text uses [IosevkaTerm Nerd Font](https://github.com/ryanoasis/nerd-fonts) when it is installed, and Cascadia Mono or Consolas otherwise.

## How it works

| | |
|---|---|
| **Round** | One go at a text made of whole quotes, about 30 to 60 seconds at your recent WPM (40 on the first run), never more than 90. |
| **WPM** | Correct characters per minute, divided by five. Mistakes add nothing, even corrected ones. |
| **Accuracy** | The share of keystrokes that were right, counting mistakes you later fixed. |
| **Recent WPM** | The average of your last 10 rounds, in any language. It sets the length of the next round. |
| **Ghost** | A faint mark on the progress bar, from your first keystroke: where you would be typing at your recent WPM. It stops at the end of the bar, and there is none until you have a round. VoiceOver adds whether you are ahead of it or behind. Turn it off with "Mostrar tu marca en la barra de progreso" in **Ajustes → Ajustes**. |
| **Record** | A round that beats every earlier one in the same language. You get a <code>NUEVO RÉCORD</code> badge (macOS: the WPM counts up and the badge pops in, without animation if Reduce Motion is on). |
| **Achievement** | Something your history earns: the first round, 100, 500 and 1000 rounds, a round with no errors, a round at 50, 60, 80 or 100 WPM, a round in each language, and 7 or 30 days in a row. Nothing is stored: a copied history brings its achievements. The results show the ones a round earned as <code>LOGRO: Primera ronda, 50 ppm</code>, with the names separated by commas. |
| **Streak** | Days in a row with at least one round, counted back from today (from yesterday while today has no round yet, so it does not read 0 every morning). The results show <code>Racha: 12 días</code> from 2 days on; **Ajustes → Historial** also shows your best streak. While today has no round, the menu bar or tray icon carries a small dot. |
| **Daily goal** | 3 rounds a day, fixed. The results show <code>Hoy: 2 de 3</code>, and <code>Objetivo de hoy cumplido</code> from the third on. One round a day is enough to keep the streak. |
| **Ranking** | The best round of each person in each language and built-in collection (12 rankings), top 20. Only rounds with at least 95 % accuracy count; your own collections never do. On macOS you take part from your first round, under a random `RandomUser-` name until you change it; on Windows, once you type a name. Empty the name to leave. |
| **Weak key** | A key you miss more often than your keys overall, once it has at least 20 keystrokes. A weak pair is a key you miss more right after one particular key. The recent keystrokes of a key count more than its old ones, so it stops being weak as you improve; a key you stop typing keeps its tip until you practise it again. A **slow key** is the same for time: a key you take longer on than on your keys overall, once it has 20 timed keystrokes (the time since the keystroke before; pauses over 2 s and letters that need a dead key, such as á, are left out). A slow pair is a key you take longer on right after one particular key. |
| **Tip** | One sentence per weak key or pair, from what you typed instead: the key next to it, the same finger on another row, the other hand, a stretch of the index finger, a skipped letter, a missing or extra Shift or accent. Then one per slow key or pair, from where the fingers are (`Dudas en «B»: tardas un 41% más que en el resto.`): a stretch of the index finger, a key off the home row, the same finger twice, a change of row, a double letter. The worst one shows under the results, except on a round that takes a weak key or pair off the list by lowering its own miss rate: that round shows **Progreso** instead (`«P» ya no es una tecla débil.`). **Ajustes → Análisis** has the keyboard map, the miss rate of each finger and each hand, and the rest. |
| **Adaptive practice** | Quotes with more of your weak or slow keys and pairs are more likely to be picked for the next round. |

The interface is in Spanish. The quotes come in Spanish or English: <kbd>Tab</kbd> switches.

### Built-in collections

| Collection | What you type |
|---|---|
| **General** | Everyday sentences, good for warming up |
| **Estoicismo** | Marcus Aurelius, Seneca, Epictetus |
| **Programación** | Quotes from people who shaped software |
| **El arte de la guerra** | Sun Tzu |
| **Cine** | Lines from films |
| **Libros de culto** | Cult books |

Every themed collection has at least 30 quotes in each language, each with a verifiable source shown under the text.

## Shortcuts

| Key | Action |
|-----|--------|
| <kbd>⌥⇧T</kbd><br/><kbd>Alt+Shift+T</kbd> on Windows | Open / close (change it with **Cambiar** in **Ajustes…**). On macOS it must include ⌘, ⌥ or ⌃, and ⌘+letter or ⌘+number (with or without ⇧) is refused because apps use it, as is ⌥ plus any key that types a character, such as ⌥+letter or ⌥+ (`]` on a Spanish keyboard). On Windows it must include Ctrl, Alt or Win, and Ctrl+letter or Ctrl+number (with or without Shift) is refused, as are Alt plus a key that types (menus use it) and Ctrl+Alt plus a key that types (Ctrl+Alt is AltGr: `@`, `€`, `#` on a Spanish keyboard), as well as the window shortcuts Ctrl or Alt plus Tab, Esc or F4, and Alt+Space. |
| <kbd>Tab</kbd> | Switch language (Español / English) |
| <kbd>⇧Tab</kbd> | Choose a collection |
| <kbd>Enter</kbd> | New round |
| <kbd>Esc</kbd> | Close |
| <kbd>⌘,</kbd> | macOS: open **Ajustes** (also the gear in the panel header) |

<img align="right" width="380" alt="Collection picker: a filter field, favorites starred and listed first, the current collection checked, and the import button" src="docs/assets/picker.png" />

In the collection picker:

- type to filter (case and accent insensitive)
- <kbd>Ctrl+J</kbd>/<kbd>Ctrl+K</kbd> or <kbd>↑</kbd><kbd>↓</kbd> to move
- <kbd>Ctrl+F</kbd> to star a favorite (favorites are listed first, with ★)
- <kbd>Ctrl+I</kbd> or the **＋ Importar colección…** button to import
- <kbd>Enter</kbd> to choose, <kbd>Esc</kbd> to go back

While typing, <kbd>⌥⌫</kbd> (<kbd>Ctrl+Backspace</kbd> on Windows) deletes the last word, as in any text field.

The **Otra ronda** and **Cerrar** buttons, the language and collection pills and the picker rows can also be clicked.

<br clear="right"/>

## Your own collections

A collection is a JSON file:

```json
{
  "name": "Programación",
  "quotes": [
    {"text": "Simplicity is prerequisite for reliability.", "source": "Edsger W. Dijkstra"},
    {"text": "Una frase sin fuente."}
  ]
}
```

- `name` is required; it is what the picker shows.
- Each quote needs `text`; `source` is optional and shown under the text.
- Sentences over 300 characters (90 s at 40 wpm) or empty are skipped.
- Whitespace runs (line breaks, tabs) become one space.
- Sentences with emoji or wide characters (Chinese, Japanese, Korean) are skipped.
- Files over 1 MB are refused on import and ignored in the folder.
- Your collections have no language: the same sentences are used whatever tab selects.

Files live in `~/Library/Application Support/AiberTyper/Colecciones`. In **Ajustes… → Colecciones** (menu bar or tray icon) you can pick the active collection, star favorites (☆) and:

- **Importar…** (also in the picker) first explains the format (with a "No volver a mostrar este mensaje nunca más" checkbox), then checks the files you pick and copies the valid ones into that folder. An existing file with the same name is moved to the Trash before the new one is written; re-importing a file from the folder itself is safe.
- **Abrir carpeta** opens the folder, to edit or delete files by hand. Changes show up the next time you open the picker or Ajustes.

<img width="100%" alt="The settings window on Windows, its five tabs side by side: Ajustes with the shortcut, the language and the options; Colecciones with the collections and their stars; Historial with the streak, the activity calendar and the achievements; Análisis with the key heat map, the fingers and a tip; Ranking with the name and the best rounds" src="docs/assets/windows-settings.png" />

**Ajustes → Ajustes** also holds the language, the "Mostrar tu marca en la barra de progreso" checkbox (the ghost, under **Panel**), the "Cursor que se desliza" checkbox (under **Panel**: the caret slides from one letter to the next instead of jumping, never with Reduce Motion or, on Windows, with animation effects off), the "Abrir al iniciar sesión" checkbox (under **Inicio**, read from the system, so a change made in System Settings or in the Windows Task Manager shows) and the "Mostrar el formato al importar" checkbox; **Ajustes → Historial** shows your current and best streak and an activity calendar of the last weeks (one cell per day, darker the more rounds; hover or click a day to see how many), then under **Logros** every achievement, the earned ones with the date of the round that earned them and the rest dimmed with their rule, then under **Velocidad** your average, the record of each language you have practised, mean accuracy, the last 20 rounds (click a bar to see that round's speed, accuracy and time) and the latest ones; **Ajustes → Análisis** shows how often you miss each letter key (or, with **Velocidad** next to **Teclas**, how much slower or faster than your mean each one is), each finger (eight bars, thumbs left out) and each hand, and your tips; **Ajustes → Ranking** holds the name you take part with (empty: you do not take part) and shows the top 20 of the language and collection you pick, your row in pink.

Under **Consejos**, use the arrows to read up to four tips, one card at a time. The arrows cycle through the deck in both directions. The cards switch without animation if Reduce Motion is on. Tips name fingers by the QWERTY letter positions, which Spanish and US keyboards share.

See [`examples/Programming.json`](examples/Programming.json) for a ready-to-import example. [`examples/AIProgramming.es.json`](examples/AIProgramming.es.json) is a larger one in Spanish: 64 tactics for programming with AI, each tagged with the reading behind it ([sources](examples/AIProgramming.es.sources.md)).

## Your data

On Windows, everything stays on your computer until you type a name in **Ajustes → Ranking**. While you have a name (on macOS, a random one from the start), after each round that counts the app sends that name, a random id of your computer, the language, the collection, the WPM and the accuracy to the ranking server (a Cloudflare Worker, [`server/`](server/)), which keeps only your best round of each ranking. The **Ranking** tab reads the ranking from the same server. Empty the name to stop both; to remove your rows from the server, open an issue.

| What | Where |
|---|---|
| Finished rounds | `~/Library/Application Support/AiberTyper/history.json` |
| Hits, misses and time per key (totals per key, including which key you hit instead and the summed time; no log of what you typed. An older version reading this file drops the times) | `~/Library/Application Support/AiberTyper/stats.json` |
| Your collections | `~/Library/Application Support/AiberTyper/Colecciones/` |
| Language, collection, favorites, shortcut | `defaults read com.aiber.AiberTyper` |

`brew uninstall --zap aibertyper` removes all of it. Without Homebrew, delete the app and the paths above.

On Windows the same files live in `%APPDATA%\AiberTyper`: `history.json`, `stats.json`, `Colecciones\` and `settings.json` (language, collection, favorites, shortcut, and the ranking name and id once you take part). `history.json` and `stats.json` have the same format on both systems, so you can copy them from one computer to another. Uninstalling keeps this folder; delete it to remove your data.

## Build from source

Swift 5.10 and the Command Line Tools are enough; there are no dependencies.

```sh
src/mac/test.sh    # self-check, must print "self-check OK"
src/mac/build.sh   # builds build/AiberTyper.app (UNIVERSAL=1 for arm64 + x86_64)
open build/AiberTyper.app
```

The login item points at whatever app you tick the box from, so the development build in `build/` registers itself if you tick **Abrir al iniciar sesión** while running it (on Windows too). Untick it before deleting that build.

The Windows app lives in [`src/windows/`](src/windows): Go, no dependencies, Win32 and GDI+ (no web view). It builds from macOS, Linux or Windows:

```sh
src/windows/build.sh   # builds build/windows/AiberTyper.exe
src/windows/test.sh    # its tests, including the vectors exported from the Swift code
```

The Swift code is the reference for both apps. `src/mac/export-shared.sh` exports the built-in collections and test vectors from it into `src/windows/shared`, and CI fails when they are stale or when the Go port disagrees with them.

`src/mac/readme-assets.sh` renders the banner, screenshots and demo GIFs in [`docs/assets`](docs/assets) from the app's real views. Contributor notes are in [`AGENTS.md`](AGENTS.md), the vocabulary in [`GLOSSARY.md`](GLOSSARY.md), the benchmark in [`src/mac/bench.sh`](src/mac/bench.sh) (about a minute; it fails over budget) and planned work in [`ROADMAP.md`](ROADMAP.md).

<details>
<summary><b>Releasing</b></summary>

Push a tag such as `v0.2.0` on `main` (`git tag -a v0.2.0 origin/main -m "AiberTyper 0.2.0" && git push origin v0.2.0`, or **Draft a new release** with target `main`); tags on any other commit are refused. The [release workflow](.github/workflows/release.yml) runs the self-check, builds a universal app, publishes `AiberTyper-0.2.0.zip` and `AiberTyper-0.2.0-windows-x64.zip` on GitHub Releases and updates the cask in [AitorBermeRuiz/homebrew-tap](https://github.com/AitorBermeRuiz/homebrew-tap).

Repository secrets it reads (all optional):

| Secret | Purpose |
|--------|---------|
| `HOMEBREW_TAP_TOKEN` | Fine-grained token with *Contents: read and write* on `homebrew-tap`; without it the tap is not updated. |
| `MACOS_CERT_P12`, `MACOS_CERT_PASSWORD`, `MACOS_SIGN_IDENTITY` | Developer ID Application certificate (base64 `.p12`), its password and its name. Without them the app is ad-hoc signed. |
| `NOTARY_APPLE_ID`, `NOTARY_TEAM_ID`, `NOTARY_PASSWORD` | Apple ID, team id and app-specific password for notarization (needs the certificate secrets too; all three or none). Once set, the cask stops removing the quarantine flag. |

| `SIGNPATH_API_TOKEN` | SignPath API token of a submitter; with the repository variable `SIGNPATH_ORGANIZATION_ID`, the Windows exe is signed (see [Code signing policy](#code-signing-policy)). Without it the exe is not signed. |

</details>

## Code signing policy

Free code signing provided by [SignPath.io](https://about.signpath.io), certificate by [SignPath Foundation](https://signpath.org).

- Only `AiberTyper.exe` is signed, built from this repository by the [release workflow](.github/workflows/release.yml). Every signing request is approved by hand.
- Committers and reviewers: [Aitor Bermejo Ruiz](https://github.com/AitorBermeRuiz)
- Approvers: [Aitor Bermejo Ruiz](https://github.com/AitorBermeRuiz)
- Privacy: the Windows program, the one signed through SignPath, will not transfer any information to other networked systems unless specifically requested by the user or the person installing or operating it. The installer downloads the app from GitHub; the Windows app itself makes no network requests unless the user joins the online ranking by typing a name in **Ajustes → Ranking**. Then it sends that name, a random id of the PC and each round that counts to the ranking server, and reads the ranking from it, until the user empties the name. The macOS app sends each round that counts to the online ranking under a random name unless the user empties the name in **Ajustes → Ranking**.

## License

[MIT](LICENSE). The agent skills under `.agents/skills/` keep their own MIT licenses.

<div align="center">
<br/>
<img src="design/brand/logo.svg" width="48" alt="Aiber logo" />
<br/>
<sub>An <strong>Aiber</strong> product · <a href="#top">back to top ↑</a></sub>
</div>
