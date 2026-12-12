**MenuCalc for Mac** — a simple calculator that lives in your menu bar. Universal app (Apple Silicon M1–M4 and Intel), macOS 13 Ventura or later.

### Install
1. Download **MenuCalc-…dmg** below and open it.
2. Drag **MenuCalc** onto the **Applications** folder.
3. Open MenuCalc from Applications. The first time, macOS will say it can't verify the developer (the app isn't notarized by Apple):
   - Click **Done**, then open **System Settings ▸ Privacy & Security**, scroll down and click **Open Anyway** next to "MenuCalc was blocked", then **Open Anyway** again.
   - Or in Terminal: `xattr -dr com.apple.quarantine /Applications/MenuCalc.app`
4. A **±** icon appears in the menu bar (top-right). Click it to open the calculator.

### What's inside
- **Basic** — + − × ÷, **%**, ±, **( )** parentheses, backspace.
- **Scientific** — 2nd (inverse trig), Deg/Rad, x², x³, xʸ, eˣ, 10ˣ, 1/x, √, ∛, ln, log, log₂, sin/cos/tan, sinh/cosh/tanh, x!, |x|, π, e, Ans, Rand, ʸ√x, EE, mod, nCr, nPr.
- **Computing** — HEX / DEC / OCT / BIN (64-bit) with live conversions, A–F, AND, OR, XOR, NOT, <<, >>, ROL, ROR, mod, 2's complement.
- **Tape** — every calculation and result, oldest to newest; click a line to reuse its result; **Clear** empties it.
- **Auto / Light / Dark** appearance button, and a red **Quit** button.

### Use
- Click **±** in the menu bar to open; **Esc** or clicking elsewhere hides it.
- If the icon is hidden behind the MacBook notch, open MenuCalc again from Applications and it appears as a small floating window. To move the icon, hold **⌘** and drag it to the right.
- Keyboard: digits, `+ - * / ^ % ( )`, `Enter` or `=`, `Delete` (backspace). In Computing, `a`–`f` type hex digits and `& | ~ < >` are bit operations.
- Shortcuts: ⌘1/⌘2/⌘3 switch mode, ⌘T shows the tape, ⇧⌘K clears it, ⌘C copies the result, ⌘Q quits.
- Right-click the icon for Open at Login, Dark Mode and Quit.
