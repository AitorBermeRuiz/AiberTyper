# Roadmap

Known limits and work planned for later. Nothing here is scheduled.

- Themes: only the Aiber Bermejo style is implemented. Others are mockups in `design/mockups/`.
- Picker: no scroll, no mouse wheel handling for long lists.
- Shortcut recorder inside the picker.
- Distribution through the gentle-shell installer.
- The Análisis tab (key heat map, misses by finger and hand, the tip deck) is Mac only; Windows shows the first tip under the results.
- The round speed curve and its consistency (`Regularidad`) on the results screen are Mac only (#31); the Windows results keep the history bars alone.
- The activity calendar, the Historial streak numbers and the achievement list are Mac only, like the whole settings window; Windows shows the streak and the daily goal in the results only.
- Activity calendar: while the settings window stays open across midnight, "today" moves on the next redraw, not exactly at midnight.
- Windows: the midnight timer that clears or adds the tray dot may fire late after the PC sleeps, so the dot can lag until it fires or a round ends.
- Long histories: launch and the keystroke that ends a round take longer with every saved round (on an M2, ending a round takes 23 ms with 1,000 rounds and 81 ms with 5,000). `History.add` decodes the whole file again and `History.earned` runs twice; `roundsToday` and `streak` call the calendar once per round.
- Online ranking: the repository is public, so the server cannot tell a real round from a forged request: it checks that values are plausible and limits requests per IP, and bad entries are deleted by hand (`server/README.md`). A name change reaches the server with the next round that counts.
- Windows: a ranking name with emoji shows boxes for them, because GDI+ has no font fallback.
- Tips assume QWERTY letter positions (Spanish and US keyboards). Dvorak or AZERTY users get wrong finger names; reading the keyboard layout would fix it.
- Windows: code signing. Unsigned, SmartScreen warns on browser downloads and Smart App Control (Windows 11) blocks the app. `release.yml` signs through SignPath once the project is accepted (README "Code signing policy").
- Windows: a start-at-sign-in option, a native arm64 build (needs GDI+ calls without float arguments), winget.
- Windows: the panel is drawn by hand and exposes nothing to screen readers (the Mac app labels every element for VoiceOver); it needs a UI Automation provider.
- Windows: the UI is checked through the CI `windows` job (`SendInput`, screenshots and `src/windows/bench`), not on a physical Windows PC.
- Windows: the ghost jumps on the 500 ms stats tick instead of moving continuously like on the Mac (a frame timer for the whole round would break the bench's CPU budget).
- Windows: the import help shows the JSON example in the task dialog's proportional font.
- Windows: a history read that fails once (antivirus or OneDrive holding the file) makes the history read-only until the app restarts, the same rule as the Mac but likelier on Windows. A short retry before giving up would cover it.
- Windows: the Go port counts runes where Swift counts characters (grapheme clusters). Text is NFC-normalized, so this only shows with combining sequences that have no precomposed form: such a quote counts one extra character, and Backspace in the picker filter removes one code point.
