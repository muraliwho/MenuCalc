import AppKit
import SwiftUI
import ServiceManagement

/// MenuCalc: a menu-bar-only calculator (no Dock icon, no main window).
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

/// Launch-at-login switch (works when the app is in /Applications).
@MainActor
final class LoginItem: ObservableObject {
    @Published private(set) var isEnabled = SMAppService.mainApp.status == .enabled

    func set(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("MenuCalc: launch at login change failed: \(error.localizedDescription)")
        }
        isEnabled = SMAppService.mainApp.status == .enabled
    }

    func refresh() { isEnabled = SMAppService.mainApp.status == .enabled }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private var statusItem: NSStatusItem!
    private let popover = NSPopover()
    private let calculator = CalculatorModel()
    private let loginItem = LoginItem()
    private var keyMonitor: Any?
    private var lastClose = Date.distantPast

    func applicationDidFinishLaunching(_ notification: Notification) {
        installEditMenu()

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            let image = NSImage(systemSymbolName: "plus.forwardslash.minus", accessibilityDescription: "MenuCalc")
            image?.isTemplate = true
            button.image = image
            button.toolTip = "MenuCalc — click to open, right-click for options"
            button.target = self
            button.action = #selector(statusItemClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }

        let view = CalculatorView(
            model: calculator,
            loginItem: loginItem,
            onHide: { [weak self] in self?.closePopover() },
            onQuit: { NSApp.terminate(nil) }
        )
        let hosting = NSHostingController(rootView: view)
        hosting.sizingOptions = [.preferredContentSize]
        popover.contentViewController = hosting
        popover.behavior = .transient          // clicking elsewhere hides it
        popover.animates = true
        popover.delegate = self

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            return self.handleKey(event)
        }

        // First launch (or launched with --show): open the calculator so it's easy to find.
        let firstLaunch = !UserDefaults.standard.bool(forKey: "MenuCalc.launchedBefore")
        UserDefaults.standard.set(true, forKey: "MenuCalc.launchedBefore")
        if firstLaunch || CommandLine.arguments.contains("--show") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in self?.showPopover() }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
    }

    // MARK: Status item

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            showStatusMenu()
        } else if popover.isShown {
            closePopover()
        } else if Date().timeIntervalSince(lastClose) > 0.25 {
            // (A transient popover closes on mouse-down over the icon; don't reopen on mouse-up.)
            showPopover()
        }
    }

    private func showPopover() {
        guard let button = statusItem.button else { return }
        if #available(macOS 14.0, *) { NSApp.activate() } else { NSApp.activate(ignoringOtherApps: true) }
        loginItem.refresh()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    private func closePopover() {
        if popover.isShown { popover.performClose(nil) }
    }

    func popoverDidClose(_ notification: Notification) {
        lastClose = Date()
    }

    private func showStatusMenu() {
        closePopover()
        let menu = NSMenu()
        let open = NSMenuItem(title: "Open Calculator", action: #selector(openFromMenu), keyEquivalent: "")
        open.target = self
        menu.addItem(open)
        menu.addItem(.separator())
        let login = NSMenuItem(title: "Open at Login", action: #selector(toggleLogin), keyEquivalent: "")
        login.target = self
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit MenuCalc", action: #selector(quitApp), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)

        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func openFromMenu() { showPopover() }
    @objc private func toggleLogin() { loginItem.set(SMAppService.mainApp.status != .enabled) }
    @objc private func quitApp() { NSApp.terminate(nil) }

    // MARK: Keyboard

    private func handleKey(_ event: NSEvent) -> NSEvent? {
        guard popover.isShown else { return event }
        if event.keyCode == 53 { closePopover(); return nil }          // Esc hides

        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if flags.contains(.command) {
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "q": NSApp.terminate(nil); return nil
            case "c": copyResult(); return nil
            case "v":
                if let text = NSPasteboard.general.string(forType: .string) { calculator.paste(text) }
                return nil
            default: return event
            }
        }

        switch event.keyCode {
        case 36, 76: calculator.equals(); return nil                   // Return, keypad Enter
        case 51: calculator.backspace(); return nil                    // Delete
        case 117: calculator.clear(); return nil                       // Forward delete
        default: break
        }

        guard let c = event.characters?.first else { return event }
        switch c {
        case "0"..."9": calculator.digit(c)
        case ".", ",": calculator.decimalPoint()
        case "+": calculator.operation("+")
        case "-": calculator.operation("−")
        case "*", "x", "X": calculator.operation("×")
        case "/": calculator.operation("÷")
        case "%": calculator.percent()
        case "=": calculator.equals()
        case "c", "C": calculator.clear()
        case "_": calculator.toggleSign()
        default: return event
        }
        return nil
    }

    private func copyResult() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(calculator.copyText, forType: .string)
    }

    /// Accessory apps have no visible menu bar; a main menu still enables standard shortcuts.
    private func installEditMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Quit MenuCalc", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        main.addItem(appItem)
        NSApp.mainMenu = main
    }
}
