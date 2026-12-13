import AppKit
import SwiftUI
import Combine
import ServiceManagement
import Carbon

/// MenuCalc: a menu-bar calculator (no Dock icon, no main window).
@main
struct MenuCalcLauncher {
    @MainActor
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}

/// "Open at Login" switch (works when the app is in /Applications).
@MainActor
final class LoginItem: ObservableObject {
    @Published private(set) var isEnabled = SMAppService.mainApp.status == .enabled

    func set(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("MenuCalc: Open at Login change failed: \(error.localizedDescription)")
        }
        refresh()
    }

    func refresh() { isEnabled = SMAppService.mainApp.status == .enabled }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate, NSWindowDelegate {
    private var statusItem: NSStatusItem!
    private let popover = NSPopover()
    private var panel: NSPanel?
    private let state = AppState()
    private let loginItem = LoginItem()
    private var keyMonitor: Any?
    private var scrollMonitor: Any?
    private var scrollAccumulated: CGFloat = 0
    private var lastClose = Date.distantPast
    private var launchedAtLogin = false
    private var cancellables = Set<AnyCancellable>()
    private var hotKey: HotKey?

    // MARK: Launch

    func applicationWillFinishLaunching(_ notification: Notification) {
        if let event = NSAppleEventManager.shared().currentAppleEvent,
           event.eventID == AEEventID(kAEOpenApplication),
           event.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == OSType(keyAELaunchedAsLogInItem) {
            launchedAtLogin = true
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        installMainMenu()

        // Once, place the icon at the right end of the menu bar (away from the notch).
        if !UserDefaults.standard.bool(forKey: "MenuCalc.iconPlacedRight.v1") {
            UserDefaults.standard.set(true, forKey: "MenuCalc.iconPlacedRight.v1")
            UserDefaults.standard.set(Self.rightmostPosition, forKey: Self.positionKey)
        }
        createStatusItem()

        let hosting = NSHostingController(rootView: makeRootView())
        hosting.sizingOptions = [.preferredContentSize]
        popover.contentViewController = hosting
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self

        state.$theme
            .sink { [weak self] theme in self?.apply(theme) }
            .store(in: &cancellables)

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            return self.handleKey(event)
        }
        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            guard let self else { return event }
            return self.handleScroll(event)
        }

        // ⌥⌘C opens or hides the calculator from anywhere (handy when the icon is behind the notch).
        hotKey = HotKey(keyCode: kVK_ANSI_C, modifiers: cmdKey | optionKey) { [weak self] in
            self?.toggleFromShortcut()
        }

        state.$showInDock
            .sink { [weak self] show in self?.applyDockIcon(show) }
            .store(in: &cancellables)

        // Opened by hand (not at login): show the calculator so you know it's running.
        if !launchedAtLogin || CommandLine.arguments.contains("--show") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [weak self] in
                guard let self else { return }
                if CommandLine.arguments.contains("--popover") { self.showPopover() } else { self.showPanel() }
            }
        }
        if let i = CommandLine.arguments.firstIndex(of: "--mode"), i + 1 < CommandLine.arguments.count,
           let mode = CalcMode(rawValue: CommandLine.arguments[i + 1]) {
            state.mode = mode
        }
        if CommandLine.arguments.contains("--tape") { state.showTape = true }
        if CommandLine.arguments.contains("--demo") { runDemo() }
        if let i = CommandLine.arguments.firstIndex(of: "--theme"), i + 1 < CommandLine.arguments.count,
           let theme = Theme(rawValue: CommandLine.arguments[i + 1]) {
            state.theme = theme
        }
    }

    // MARK: Menu bar icon

    private static let autosaveName = "MenuCalcStatusItem"
    /// macOS stores an icon's menu bar position (distance from the right edge) under this key.
    private static let positionKey = "NSStatusItem Preferred Position MenuCalcStatusItem"
    private static let rightmostPosition = 1.0

    private func createStatusItem() {
        UserDefaults.standard.set(true, forKey: "NSStatusItem Visible \(Self.autosaveName)")
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.autosaveName = Self.autosaveName       // remembers where you ⌘-drag it
        statusItem.isVisible = true
        if let button = statusItem.button {
            let image = NSImage(systemSymbolName: "plus.forwardslash.minus", accessibilityDescription: "MenuCalc")
            image?.isTemplate = true
            button.image = image
            button.toolTip = "MenuCalc — click to open, right-click for options"
            button.target = self
            button.action = #selector(statusItemClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
    }

    /// Re-creates the icon at the right end of the menu bar, next to the system icons.
    @objc func moveIconRight() {
        if popover.isShown { popover.performClose(nil) }
        NSStatusBar.system.removeStatusItem(statusItem)
        UserDefaults.standard.set(Self.rightmostPosition, forKey: Self.positionKey)
        createStatusItem()
    }

    /// Double-clicking MenuCalc again (or clicking its Dock icon) brings up the calculator.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showPanel()
        return false
    }

    private func toggleFromShortcut() {
        if calculatorIsShown { hideCalculator() } else { showPanel() }
    }

    private func applyDockIcon(_ show: Bool) {
        NSApp.setActivationPolicy(show ? .regular : .accessory)
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        if let scrollMonitor { NSEvent.removeMonitor(scrollMonitor) }
    }

    /// Sample input used for the screenshots made by the build (only with --demo).
    private func runDemo() {
        let c = state.calculator
        c.openParen(); c.digit("2"); c.binaryOperator("+"); c.digit("3"); c.closeParen()
        c.binaryOperator("×"); c.digit("4"); c.equals()
        for d in "200" { c.digit(d) }; c.binaryOperator("+"); for d in "10" { c.digit(d) }; c.postfix("%"); c.equals()
        c.function("sin"); for d in "30" { c.digit(d) }; c.closeParen(); c.equals()
        for d in "1250" { c.digit(d) }; c.binaryOperator("×"); for d in "12" { c.digit(d) }
        let p = state.programmer
        p.setBase(.hex); p.clear()
        p.digits("FF"); p.binaryOperator(" & "); p.digits("3C"); p.equals()
        p.digits("1A"); p.binaryOperator(" << "); p.digit("4")
    }

    private func makeRootView() -> RootView {
        RootView(state: state, loginItem: loginItem,
                 onHide: { [weak self] in self?.hideCalculator() },
                 onMoveIcon: { [weak self] in self?.moveIconRight() })
    }

    private func appearance(for theme: Theme) -> NSAppearance? {
        switch theme {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }

    /// Popovers and panels keep their own appearance, so set it on each, not just the app.
    private func apply(_ theme: Theme) {
        let look = appearance(for: theme)
        NSApp.appearance = look
        popover.appearance = look
        popover.contentViewController?.view.appearance = look
        panel?.appearance = look
        panel?.contentViewController?.view.appearance = look
    }

    // MARK: Showing and hiding

    private var calculatorIsShown: Bool { popover.isShown || panel?.isVisible == true }

    private var calculatorWindows: [NSWindow] {
        [popover.contentViewController?.view.window, panel].compactMap { $0 }
    }

    // MARK: Calendar scrolling (trackpad swipe or mouse wheel over the calendar)

    private func handleScroll(_ event: NSEvent) -> NSEvent? {
        guard state.showCalendar, let window = event.window,
              calculatorWindows.contains(where: { $0 === window }),
              let view = (window === panel ? panel?.contentViewController?.view : popover.contentViewController?.view)
        else { return event }
        let local = view.convert(event.locationInWindow, from: nil)
        let point = CGPoint(x: local.x, y: view.isFlipped ? local.y : view.bounds.height - local.y)
        guard state.calendarFrame.contains(point) else { return event }

        if event.phase == .began { scrollAccumulated = 0 }
        if !event.momentumPhase.isEmpty { return nil }          // ignore inertia after the swipe
        let dx = event.scrollingDeltaX, dy = event.scrollingDeltaY
        scrollAccumulated += abs(dx) >= abs(dy) ? -dx : -dy
        let threshold: CGFloat = event.hasPreciseScrollingDeltas ? 40 : 1
        if abs(scrollAccumulated) >= threshold {
            state.calendarModel.shift(by: scrollAccumulated > 0 ? 1 : -1)
            scrollAccumulated = 0
        }
        return nil
    }

    private func activate() {
        if #available(macOS 14.0, *) { NSApp.activate() } else { NSApp.activate(ignoringOtherApps: true) }
    }

    private func showPopover() {
        guard let button = statusItem.button else { return }
        state.calendarModel.goToToday()
        panel?.orderOut(nil)
        activate()
        loginItem.refresh()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    /// Floating window near the top-right corner, used when the menu bar icon is hidden.
    private func showPanel() {
        if popover.isShown { popover.performClose(nil) }
        if panel?.isVisible != true { state.calendarModel.goToToday() }
        if panel == nil {
            let hosting = NSHostingController(rootView: makeRootView())
            hosting.sizingOptions = [.preferredContentSize, .intrinsicContentSize]
            let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 360, height: 500),
                            styleMask: [.titled, .closable, .fullSizeContentView],
                            backing: .buffered, defer: false)
            p.contentViewController = hosting
            p.title = "MenuCalc"
            p.titleVisibility = .hidden
            p.titlebarAppearsTransparent = true
            p.isFloatingPanel = true
            p.level = .floating
            p.hidesOnDeactivate = false
            p.isReleasedWhenClosed = false
            p.isMovableByWindowBackground = true
            p.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
            p.delegate = self
            p.appearance = appearance(for: state.theme)
            hosting.view.appearance = appearance(for: state.theme)
            panel = p
        }
        guard let panel else { return }
        loginItem.refresh()
        if !panel.isVisible, let screen = NSScreen.main {
            if let view = panel.contentViewController?.view {
                view.layoutSubtreeIfNeeded()
                panel.setContentSize(view.fittingSize)
            }
            let size = panel.frame.size
            let area = screen.visibleFrame
            panel.setFrameOrigin(NSPoint(x: area.maxX - size.width - 12, y: area.maxY - size.height - 8))
        }
        activate()
        panel.makeKeyAndOrderFront(nil)
    }

    private func hideCalculator() {
        if popover.isShown { popover.performClose(nil) }
        panel?.orderOut(nil)
    }

    func popoverDidClose(_ notification: Notification) { lastClose = Date() }

    // MARK: Status item

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            showStatusMenu()
        } else if popover.isShown {
            hideCalculator()
        } else if Date().timeIntervalSince(lastClose) > 0.25 {
            // (A transient popover closes on mouse-down over the icon; don't reopen on mouse-up.)
            showPopover()
        }
    }

    private func showStatusMenu() {
        hideCalculator()
        let menu = NSMenu()
        func item(_ title: String, _ action: Selector, key: String = "", on: Bool? = nil) {
            let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
            i.target = self
            if let on { i.state = on ? .on : .off }
            menu.addItem(i)
        }
        item("Open Calculator", #selector(openFromMenu))
        menu.addItem(.separator())
        for (n, mode) in CalcMode.allCases.enumerated() {
            let i = NSMenuItem(title: mode.rawValue, action: #selector(selectMode(_:)), keyEquivalent: "\(n + 1)")
            i.target = self
            i.tag = n
            i.state = state.mode == mode ? .on : .off
            menu.addItem(i)
        }
        menu.addItem(.separator())
        item("Show Tape", #selector(toggleTape), on: state.showTape)
        item("Clear Tape", #selector(clearTape))
        item("Dark Mode", #selector(toggleDark), on: state.theme == .dark)
        item("Show in Dock", #selector(toggleDock), on: state.showInDock)
        item("Move Menu Bar Icon to the Right", #selector(moveIconRight))
        item("Open at Login", #selector(toggleLogin), on: SMAppService.mainApp.status == .enabled)
        menu.addItem(.separator())
        item("Quit MenuCalc", #selector(quitApp), key: "q")

        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func openFromMenu() { showPopover() }
    @objc private func selectMode(_ sender: NSMenuItem) { state.mode = CalcMode.allCases[sender.tag]; showPopover() }
    @objc private func toggleTape() { state.showTape.toggle() }
    @objc private func clearTape() { state.tape.clear() }
    @objc private func toggleDark() { state.theme = state.theme == .dark ? .light : .dark }
    @objc private func toggleDock() { state.showInDock.toggle() }
    @objc private func toggleLogin() { loginItem.set(SMAppService.mainApp.status != .enabled) }
    @objc private func quitApp() { NSApp.terminate(nil) }

    // MARK: Keyboard

    private func handleKey(_ event: NSEvent) -> NSEvent? {
        guard calculatorIsShown else { return event }
        // Keys typed in other windows (like the year picker) belong to them.
        guard let window = event.window, calculatorWindows.contains(where: { $0 === window }) else { return event }
        if event.keyCode == 53 { hideCalculator(); return nil }                 // Esc hides

        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let key = event.charactersIgnoringModifiers?.lowercased() ?? ""
        if flags == .command {
            switch key {
            case "1": state.mode = .basic; return nil
            case "2": state.mode = .scientific; return nil
            case "3": state.mode = .computing; return nil
            case "t": state.showTape.toggle(); return nil
            case "q": NSApp.terminate(nil); return nil
            case "w": hideCalculator(); return nil
            case "c": copyResult(); return nil
            case "v": paste(); return nil
            default: return event
            }
        }
        if flags == [.command, .shift], key == "k" { state.tape.clear(); return nil }
        if flags.contains(.command) || flags.contains(.control) { return event }

        return state.mode == .computing ? programmerKey(event) : decimalKey(event)
    }

    private func decimalKey(_ event: NSEvent) -> NSEvent? {
        let m = state.calculator
        switch event.keyCode {
        case 36, 76: m.equals(); return nil
        case 51: m.backspace(); return nil
        case 117: m.clear(); return nil
        default: break
        }
        guard let c = event.characters?.first else { return event }
        switch c {
        case "0"..."9": m.digit(c)
        case ".", ",": m.decimalPoint()
        case "+": m.binaryOperator("+")
        case "-": m.binaryOperator("−")
        case "*", "x", "X": m.binaryOperator("×")
        case "/": m.binaryOperator("÷")
        case "^": m.binaryOperator("^")
        case "%": m.postfix("%")
        case "!": m.postfix("!")
        case "(": m.openParen()
        case ")": m.closeParen()
        case "=": m.equals()
        case "c", "C": m.clear()
        case "p": m.insert("π")
        case "e": m.insert("e")
        case "s": m.function("sin")
        case "o": m.function("cos")
        case "t": m.function("tan")
        case "l": m.function("ln")
        case "r": m.function("√")
        default: return event
        }
        return nil
    }

    private func programmerKey(_ event: NSEvent) -> NSEvent? {
        let m = state.programmer
        switch event.keyCode {
        case 36, 76: m.equals(); return nil
        case 51: m.backspace(); return nil
        case 117: m.clear(); return nil
        default: break
        }
        guard let c = event.characters?.first else { return event }
        switch c {
        case "0"..."9": m.digit(c)
        case "a"..."f", "A"..."F": m.digit(Character(String(c).uppercased()))
        case "+": m.binaryOperator("+")
        case "-": m.binaryOperator("−")
        case "*", "x", "X": m.binaryOperator("×")
        case "/": m.binaryOperator("÷")
        case "%": m.binaryOperator(" mod ")
        case "&": m.binaryOperator(" & ")
        case "|": m.binaryOperator(" | ")
        case "^": m.binaryOperator(" ^ ")
        case "~": m.not()
        case "<": m.binaryOperator(" << ")
        case ">": m.binaryOperator(" >> ")
        case "(": m.openParen()
        case ")": m.closeParen()
        case "=": m.equals()
        default: return event
        }
        return nil
    }

    private func copyResult() {
        let text = state.mode == .computing ? state.programmer.copyText : state.calculator.copyText
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    private func paste() {
        guard let raw = NSPasteboard.general.string(forType: .string) else { return }
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: " ", with: "")
        if state.mode == .computing {
            var digits = text.uppercased()
            if digits.hasPrefix("0X") { digits.removeFirst(2) }
            if let v = try? ProgrammerEvaluator.parse(digits, base: state.programmer.base) {
                state.programmer.insertValue(v)
            }
        } else if let v = Double(text.replacingOccurrences(of: "$", with: "")), v.isFinite {
            state.calculator.insertValue(v)
        }
    }

    /// Accessory apps have no visible menu bar; a main menu still enables standard shortcuts.
    private func installMainMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Quit MenuCalc", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        main.addItem(appItem)
        NSApp.mainMenu = main
    }
}
