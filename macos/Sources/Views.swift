import SwiftUI
import AppKit

// MARK: - Root

struct RootView: View {
    @ObservedObject var state: AppState
    @ObservedObject var loginItem: LoginItem
    var onHide: () -> Void
    var onMoveIcon: () -> Void = {}

    private let tapeWidth: CGFloat = 240

    var body: some View {
        VStack(spacing: 0) {
            HeaderBar(state: state, loginItem: loginItem, onHide: onHide, onMoveIcon: onMoveIcon)
            Divider()
            ToolStrip(state: state)
            content
                .padding(.trailing, state.showTape ? tapeWidth : 0)
                .overlay(alignment: .trailing) {
                    if state.showTape {
                        HStack(spacing: 0) {
                            Divider()
                            TapeView(tape: state.tape, onUse: state.use)
                        }
                        .frame(width: tapeWidth)
                    }
                }
            if state.showCalendar {
                Divider()
                CalendarStrip(model: state.calendarModel)
            }
        }
        .fixedSize()
        .onPreferenceChange(CalendarFrameKey.self) { frame in state.calendarFrame = frame }
    }

    @ViewBuilder
    private var content: some View {
        switch state.mode {
        case .basic: DecimalCalculatorView(model: state.calculator, scientific: false)
        case .scientific: DecimalCalculatorView(model: state.calculator, scientific: true)
        case .computing: ProgrammerCalculatorView(model: state.programmer)
        }
    }
}

// MARK: - Header: modes, Tape, Light/Dark, menu, Quit

struct HeaderBar: View {
    @ObservedObject var state: AppState
    @ObservedObject var loginItem: LoginItem
    var onHide: () -> Void
    var onMoveIcon: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Picker("Mode", selection: $state.mode) {
                ForEach(CalcMode.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .help("Basic · Scientific · Computing (⌘1 ⌘2 ⌘3)")

            Spacer(minLength: 6)

            Menu {
                Toggle("Show Tape", isOn: $state.showTape)
                Toggle("Show Calendar", isOn: $state.showCalendar)
                Button("Clear Tape") { state.tape.clear() }
                Divider()
                Picker("Appearance", selection: $state.theme) {
                    Text("Match System").tag(Theme.system)
                    Text("Light").tag(Theme.light)
                    Text("Dark").tag(Theme.dark)
                }
                Toggle("Show in Dock", isOn: $state.showInDock)
                Button("Move Menu Bar Icon to the Right", action: onMoveIcon)
                Toggle("Open at Login", isOn: Binding(get: { loginItem.isEnabled }, set: { loginItem.set($0) }))
                Divider()
                Button("Hide Calculator  (Esc · ⌥⌘C)", action: onHide)
                Button("Quit MenuCalc") { NSApp.terminate(nil) }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("More options")

            Button {
                NSApp.terminate(nil)
            } label: {
                Label("Quit", systemImage: "power")
                    .labelStyle(.titleAndIcon)
                    .font(.system(size: 12, weight: .medium))
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.red)
            .help("Quit MenuCalc (⌘Q)")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}

/// Tape and Light/Dark buttons.
struct ToolStrip: View {
    @ObservedObject var state: AppState

    var body: some View {
        HStack(spacing: 8) {
            ToolbarButton(title: "Tape", symbol: "list.bullet.rectangle.portrait", isOn: state.showTape) {
                state.showTape.toggle()
            }
            .help("Show/hide the tape: numbers entered and results (⌘T)")

            ToolbarButton(title: themeTitle, symbol: state.theme.symbol, isOn: state.theme != .system) {
                state.theme = state.theme.next
            }
            .help("\(state.theme.label) — click to switch Auto → Light → Dark")

            ToolbarButton(title: "Calendar", symbol: "calendar", isOn: state.showCalendar) {
                state.showCalendar.toggle()
            }
            .help("Show/hide the calendar")
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.top, 10)
    }

    private var themeTitle: String {
        switch state.theme {
        case .system: return "Auto"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }
}

struct ToolbarButton: View {
    let title: String?
    let symbol: String
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: symbol)
                if let title { Text(title).font(.system(size: 12, weight: .medium)) }
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 6).fill(isOn ? Color.accentColor.opacity(0.22) : Color.primary.opacity(0.06)))
            .foregroundStyle(isOn ? Color.accentColor : Color.primary)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Basic & Scientific

struct DecimalCalculatorView: View {
    @ObservedObject var model: CalculatorModel
    let scientific: Bool

    var body: some View {
        VStack(spacing: 10) {
            DisplayPanel(
                secondary: model.secondaryText,
                main: model.mainText,
                isError: model.errorMessage != nil,
                badges: scientific ? [model.angleMode.rawValue] + (model.secondFunctions ? ["2nd"] : []) : [],
                onBackspace: model.backspace,
                copyText: { model.copyText }
            )
            HStack(alignment: .top, spacing: 10) {
                if scientific { scientificKeys }
                StandardKeypad(
                    percentTitle: "%",
                    decimalEnabled: true,
                    digitEnabled: { _ in true },
                    onDigit: { model.digit($0) },
                    onDecimal: model.decimalPoint,
                    onOperator: { model.binaryOperator($0) },
                    onPercent: { model.postfix("%") },
                    onSign: model.toggleSign,
                    onOpen: model.openParen,
                    onClose: model.closeParen,
                    onClear: model.clear,
                    onBackspace: model.backspace,
                    onEquals: model.equals
                )
            }
        }
        .padding(12)
    }

    private var scientificKeys: some View {
        let inv = model.secondFunctions
        func trig(_ name: String) -> KeySpec {
            KeySpec(inv ? "\(name)⁻¹" : name, .function) {
                model.function(inv ? "a" + name : name)
                model.secondFunctions = false
            }
        }
        let rows: [[KeySpec]] = [
            [KeySpec("2nd", inv ? .accent : .function) { model.secondFunctions.toggle() },
             KeySpec(model.angleMode == .degrees ? "Deg" : "Rad", .function) { model.toggleAngle() },
             KeySpec("π", .function) { model.insert("π") },
             KeySpec("e", .function) { model.insert("e") },
             KeySpec("Ans", .function) { model.insert("Ans") }],
            [KeySpec("x²", .function) { model.postfix("^2") },
             KeySpec("x³", .function) { model.postfix("^3") },
             KeySpec("xʸ", .function) { model.binaryOperator("^") },
             KeySpec("eˣ", .function) { model.insert("e^(") },
             KeySpec("10ˣ", .function) { model.insert("10^(") }],
            [KeySpec("1/x", .function) { model.postfix("^(−1)") },
             KeySpec("√x", .function) { model.function("√") },
             KeySpec("∛x", .function) { model.function("∛") },
             KeySpec("ln", .function) { model.function("ln") },
             KeySpec("log", .function) { model.function("log") }],
            [trig("sin"), trig("cos"), trig("tan"),
             KeySpec("x!", .function) { model.postfix("!") },
             KeySpec("|x|", .function) { model.function("abs") }],
            [trig("sinh"), trig("cosh"), trig("tanh"),
             KeySpec("log₂", .function) { model.function("log2") },
             KeySpec("Rand", .function) { model.insert(NumberText.entry((Double.random(in: 0..<1) * 1e6).rounded() / 1e6)) }],
            [KeySpec("ʸ√x", .function) { model.postfix("^(1÷") },
             KeySpec("EE", .function) { model.postfix("×10^(") },
             KeySpec("mod", .function) { model.binaryOperator(" mod ") },
             KeySpec("nCr", .function) { model.binaryOperator(" nCr ") },
             KeySpec("nPr", .function) { model.binaryOperator(" nPr ") }]
        ]
        return KeyGrid(rows: rows).frame(width: 290)
    }
}

// MARK: - Computing (programmer)

struct ProgrammerCalculatorView: View {
    @ObservedObject var model: ProgrammerModel

    var body: some View {
        VStack(spacing: 10) {
            DisplayPanel(
                secondary: model.secondaryText,
                main: model.mainText,
                isError: model.errorMessage != nil,
                badges: [model.base.label, "64-bit"],
                onBackspace: model.backspace,
                copyText: { model.copyText }
            )
            conversions
            HStack(alignment: .top, spacing: 10) {
                KeyGrid(rows: bitKeys).frame(width: 190)
                StandardKeypad(
                    percentTitle: "mod",
                    decimalEnabled: false,
                    digitEnabled: { model.base.allows($0) },
                    onDigit: { model.digit($0) },
                    onDecimal: {},
                    onOperator: { model.binaryOperator($0) },
                    onPercent: { model.binaryOperator(" mod ") },
                    onSign: model.toggleSign,
                    onOpen: model.openParen,
                    onClose: model.closeParen,
                    onClear: model.clear,
                    onBackspace: model.backspace,
                    onEquals: model.equals
                )
            }
        }
        .padding(12)
    }

    /// The current value in all four bases; click a row to switch base.
    private var conversions: some View {
        let value = model.currentValue
        return VStack(spacing: 3) {
            ForEach(NumberBase.allCases) { b in
                Button {
                    model.setBase(b)
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(b.label)
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(b == model.base ? Color.white : Color.secondary)
                            .frame(width: 38, height: 18)
                            .background(RoundedRectangle(cornerRadius: 4).fill(b == model.base ? Color.accentColor : Color.primary.opacity(0.08)))
                        Text(value.map { NumberText.integerDisplay($0, base: b) } ?? "—")
                            .font(.system(size: 12, design: .monospaced))
                            .lineLimit(1)
                            .truncationMode(.head)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                            .textSelection(.enabled)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Show and type numbers in \(b.label)")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.04)))
    }

    private var bitKeys: [[KeySpec]] {
        let hex = model.base == .hex
        func letter(_ c: Character) -> KeySpec {
            KeySpec(String(c), .digit, enabled: hex) { model.digit(c) }
        }
        return [
            [KeySpec("AND", .function) { model.binaryOperator(" & ") },
             KeySpec("OR", .function) { model.binaryOperator(" | ") },
             KeySpec("XOR", .function) { model.binaryOperator(" ^ ") }],
            [KeySpec("NOT", .function) { model.not() },
             KeySpec("<<", .function) { model.binaryOperator(" << ") },
             KeySpec(">>", .function) { model.binaryOperator(" >> ") }],
            [KeySpec("ROL", .function) { model.binaryOperator(" rol ") },
             KeySpec("ROR", .function) { model.binaryOperator(" ror ") },
             KeySpec("Ans", .function) { model.insertAns() }],
            [letter("D"), letter("E"), letter("F")],
            [letter("A"), letter("B"), letter("C")],
            [KeySpec("00", .digit) { model.digits("00") },
             KeySpec("FF", .digit, enabled: hex) { model.digits("FF") },
             KeySpec("2's", .function) { model.toggleSign() }]
        ]
    }
}

// MARK: - Shared pieces

struct DisplayPanel: View {
    let secondary: String
    let main: String
    let isError: Bool
    let badges: [String]
    let onBackspace: () -> Void
    let copyText: () -> String

    @State private var copied = false

    var body: some View {
        VStack(alignment: .trailing, spacing: 2) {
            HStack(spacing: 6) {
                ForEach(badges, id: \.self) { badge in
                    Text(badge)
                        .font(.system(size: 10, weight: .bold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(Color.accentColor.opacity(0.18)))
                        .foregroundStyle(Color.accentColor)
                }
                Spacer()
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(copyText(), forType: .string)
                    copied = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { copied = false }
                } label: {
                    Image(systemName: copied ? "checkmark" : "doc.on.doc")
                }
                .buttonStyle(.borderless)
                .help("Copy result (⌘C)")
                Button(action: onBackspace) { Image(systemName: "delete.left") }
                    .buttonStyle(.borderless)
                    .help("Backspace (Delete key)")
            }
            .foregroundStyle(.secondary)
            .frame(height: 18)

            Text(secondary)
                .font(.system(size: 13, design: .rounded))
                .foregroundStyle(isError ? Color.red : Color.secondary)
                .lineLimit(1)
                .truncationMode(.head)
            Text(main)
                .font(.system(size: 38, weight: .light, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.3)
                .truncationMode(.head)
                .textSelection(.enabled)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .trailing)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(0.06)))
    }
}

/// AC ± %  ÷ / ( ) ⌫  × / 7 8 9 − / 4 5 6 + / 1 2 3 = / 0 . (with a tall "=")
struct StandardKeypad: View {
    static let width: CGFloat = 316
    let percentTitle: String
    let decimalEnabled: Bool
    let digitEnabled: (Character) -> Bool
    let onDigit: (Character) -> Void
    let onDecimal: () -> Void
    let onOperator: (String) -> Void
    let onPercent: () -> Void
    let onSign: () -> Void
    let onOpen: () -> Void
    let onClose: () -> Void
    let onClear: () -> Void
    let onBackspace: () -> Void
    let onEquals: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: Key.spacing) {
            Grid(horizontalSpacing: Key.spacing, verticalSpacing: Key.spacing) {
                GridRow {
                    Key(spec: KeySpec("AC", .utility, action: onClear))
                    Key(spec: KeySpec("±", .utility, action: onSign))
                    Key(spec: KeySpec(percentTitle, .utility, action: onPercent))
                }
                GridRow {
                    Key(spec: KeySpec("(", .utility, action: onOpen))
                    Key(spec: KeySpec(")", .utility, action: onClose))
                    Key(spec: KeySpec("⌫", .utility, action: onBackspace))
                }
                ForEach([["7", "8", "9"], ["4", "5", "6"], ["1", "2", "3"]], id: \.self) { row in
                    GridRow {
                        ForEach(row, id: \.self) { d in digitKey(Character(d)) }
                    }
                }
                GridRow {
                    digitKey("0").gridCellColumns(2)
                    Key(spec: KeySpec(".", .digit, enabled: decimalEnabled, action: onDecimal))
                }
            }
            VStack(spacing: Key.spacing) {
                Key(spec: KeySpec("÷", .operation) { onOperator("÷") })
                Key(spec: KeySpec("×", .operation) { onOperator("×") })
                Key(spec: KeySpec("−", .operation) { onOperator("−") })
                Key(spec: KeySpec("+", .operation) { onOperator("+") })
                Key(spec: KeySpec("=", .operation, action: onEquals), height: Key.height * 2 + Key.spacing)
            }
            .frame(width: (Self.width - 3 * Key.spacing) / 4)
        }
        .frame(width: Self.width)
    }

    private func digitKey(_ d: Character) -> some View {
        Key(spec: KeySpec(String(d), .digit, enabled: digitEnabled(d)) { onDigit(d) })
    }
}

struct KeySpec {
    enum Kind { case digit, operation, function, utility, accent }
    let title: String
    let kind: Kind
    let enabled: Bool
    let action: () -> Void

    init(_ title: String, _ kind: Kind = .digit, enabled: Bool = true, action: @escaping () -> Void) {
        self.title = title
        self.kind = kind
        self.enabled = enabled
        self.action = action
    }
}

struct KeyGrid: View {
    let rows: [[KeySpec]]

    var body: some View {
        Grid(horizontalSpacing: Key.spacing, verticalSpacing: Key.spacing) {
            ForEach(rows.indices, id: \.self) { r in
                GridRow {
                    ForEach(rows[r], id: \.title) { Key(spec: $0) }
                }
            }
        }
    }
}

struct Key: View {
    static let height: CGFloat = 40
    static let spacing: CGFloat = 6

    let spec: KeySpec
    var height: CGFloat = Key.height

    var body: some View {
        Button(action: spec.action) {
            Text(spec.title)
                .font(.system(size: fontSize, weight: .medium, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .contentShape(Rectangle())
        }
        .buttonStyle(KeyStyle(kind: spec.kind))
        .disabled(!spec.enabled)
        .opacity(spec.enabled ? 1 : 0.35)
        .focusable(false)
    }

    private var fontSize: CGFloat {
        switch spec.kind {
        case .function, .accent: return 14
        default: return spec.title.count > 2 ? 15 : 20
        }
    }
}

struct KeyStyle: ButtonStyle {
    let kind: KeySpec.Kind

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(kind == .operation || kind == .accent ? Color.white : Color.primary)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(background)
                    .opacity(configuration.isPressed ? 0.55 : 1)
            )
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
    }

    private var background: Color {
        switch kind {
        case .digit: return Color.primary.opacity(0.11)
        case .operation: return Color.orange
        case .function: return Color.primary.opacity(0.055)
        case .utility: return Color.primary.opacity(0.2)
        case .accent: return Color.accentColor
        }
    }
}

// MARK: - Tape

struct TapeView: View {
    @ObservedObject var tape: TapeStore
    var onUse: (TapeEntry) -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Label("Tape", systemImage: "list.bullet.rectangle.portrait")
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                Button {
                    tape.clear()
                } label: {
                    Label("Clear", systemImage: "trash")
                        .font(.system(size: 12))
                }
                .buttonStyle(.borderless)
                .disabled(tape.entries.isEmpty)
                .help("Clear the tape (⇧⌘K)")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            Divider()

            if tape.entries.isEmpty {
                Spacer()
                VStack(spacing: 6) {
                    Image(systemName: "list.bullet.rectangle.portrait").font(.title2)
                    Text("No calculations yet")
                    Text("Press = and they'll appear here").font(.caption)
                }
                .foregroundStyle(.secondary)
                Spacer()
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(tape.entries) { entry in
                                TapeRow(entry: entry)
                                    .id(entry.id)
                                    .onTapGesture { onUse(entry) }
                                    .contextMenu {
                                        Button("Use Result") { onUse(entry) }
                                        Button("Copy Result") { copy(entry.result) }
                                        Button("Copy Line") { copy("\(entry.expression) = \(entry.result)") }
                                        Divider()
                                        Button("Delete") { tape.remove(entry) }
                                    }
                                Divider().padding(.leading, 12)
                            }
                        }
                    }
                    .onAppear {
                        if let last = tape.entries.last?.id { proxy.scrollTo(last, anchor: .bottom) }
                    }
                    .onChange(of: tape.entries.count) { _ in
                        if let last = tape.entries.last?.id { withAnimation { proxy.scrollTo(last, anchor: .bottom) } }
                    }
                }
            }
        }
        .background(Color.primary.opacity(0.03))
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}

struct TapeRow: View {
    let entry: TapeEntry
    @State private var hovering = false

    var body: some View {
        VStack(alignment: .trailing, spacing: 2) {
            Text(entry.expression)
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.trailing)
                .lineLimit(3)
            Text("= " + entry.result)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            HStack(spacing: 4) {
                Image(systemName: entry.mode.symbol)
                Text(entry.date, style: .time)
            }
            .font(.system(size: 10))
            .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(hovering ? Color.accentColor.opacity(0.12) : Color.clear)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .help("Click to reuse this result")
    }
}
