**MenuCalc for Mac** — a simple calculator that lives in your menu bar. Universal app (Apple Silicon M1–M4 and Intel), macOS 13 Ventura or later.

### Install
1. Download **MenuCalc-…dmg** below and open it.
2. Drag **MenuCalc** onto the **Applications** folder.
3. Open MenuCalc from Applications. The first time, macOS will say it can't verify the developer (the app isn't notarized by Apple):
   - Click **Done**, then open **System Settings ▸ Privacy & Security**, scroll down and click **Open Anyway** next to "MenuCalc was blocked", then **Open Anyway** again.
   - Or in Terminal: `xattr -dr com.apple.quarantine /Applications/MenuCalc.app`
4. A **±** icon appears in the menu bar (top-right). Click it to open the calculator.

### Use
- Click **±** to open; **Esc** or clicking elsewhere hides it.
- Type with the keyboard: digits, `+ - * /`, `%`, `Enter` or `=`, `Delete` (backspace), `c` (clear). ⌘C copies the result, ⌘V pastes a number.
- Right-click the icon (or use the ⋯ menu) for **Open at Login** and **Quit**.
