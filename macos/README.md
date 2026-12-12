# MenuCalc for Mac

A native Swift/SwiftUI menu bar calculator. Click the **±** icon in the menu bar and a simple calculator drops down; **Esc** hides it.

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
- `Sources/App.swift` — menu bar icon, popover, Esc/keyboard handling, Open at Login, Quit
- `Sources/CalculatorView.swift` — the calculator UI
- `Sources/Calculator.swift` — calculator logic (precedence, desk-calculator percent)
- `Tests/CalculatorTests.swift` — logic tests
- `Resources/` — Info.plist (menu-bar-only app) and the icon
