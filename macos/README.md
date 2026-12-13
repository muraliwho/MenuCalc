# MenuCalc for Mac

A native Swift/SwiftUI menu bar calculator with Basic, Scientific and Computing (binary/hex) modes, a calculation tape, a three-month calendar, and light/dark appearance. Click the **±** icon in the menu bar and the calculator drops down; **Esc** hides it.

**Download:** [latest release](https://github.com/muraliwho/menucalc/releases/latest) → `MenuCalc-x.y.z.dmg` (universal: Apple Silicon and Intel, macOS 13+).
Installation steps are in the release notes.

## Build it yourself

```bash
cd macos
./test.sh      # calculator logic tests
./build.sh     # → build/MenuCalc.app, MenuCalc-1.0.0.dmg, MenuCalc-1.0.0.zip
```
Needs Xcode or the Command Line Tools (`xcode-select --install`). A locally built app doesn't get the
"unverified developer" warning.

Every push to `macos/` also builds, tests and publishes a release through GitHub Actions
(`.github/workflows/macos-app.yml`) on an Apple Silicon runner.

## Files
- `Sources/App.swift` — menu bar icon, popover / floating window, keyboard shortcuts, appearance, Open at Login, Quit
- `Sources/Views.swift` — calculator screens, keypads, tape panel
- `Sources/CalendarViews.swift` — three-month calendar and year picker
- `Sources/HotKey.swift` — the ⌥⌘C shortcut
- `Sources/Models.swift` — input handling, tape storage, app settings
- `Sources/Engine.swift` — expression evaluators (decimal/scientific and 64-bit programmer) and number formatting
- `Tests/CalculatorTests.swift` — logic tests
- `Resources/` — Info.plist (menu-bar-only app) and the icon
