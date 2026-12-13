import Foundation
import Combine
import CoreGraphics

enum CalcMode: String, CaseIterable, Codable, Identifiable {
    case basic = "Basic"
    case scientific = "Scientific"
    case computing = "Computing"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .basic: return "plus.forwardslash.minus"
        case .scientific: return "function"
        case .computing: return "chevron.left.forwardslash.chevron.right"
        }
    }
}

enum Theme: String, CaseIterable, Codable {
    case system, light, dark
    var next: Theme {
        switch self {
        case .system: return .light
        case .light: return .dark
        case .dark: return .system
        }
    }
    var symbol: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .light: return "sun.max"
        case .dark: return "moon"
        }
    }
    var label: String {
        switch self {
        case .system: return "Appearance: match system"
        case .light: return "Appearance: light"
        case .dark: return "Appearance: dark"
        }
    }
}

// MARK: - Tape (history)

struct TapeEntry: Identifiable, Codable, Equatable {
    var id = UUID()
    var date = Date()
    var mode: CalcMode
    var expression: String
    var result: String
    var decimalValue: Double?
    var integerValue: Int64?
}

final class TapeStore: ObservableObject {
    @Published private(set) var entries: [TapeEntry] = []
    private let key: String
    private let limit = 500

    init(storageKey: String = "MenuCalc.tape.v1") {
        key = storageKey
        if let data = UserDefaults.standard.data(forKey: key),
           let saved = try? JSONDecoder().decode([TapeEntry].self, from: data) {
            entries = saved
        }
    }

    func add(_ entry: TapeEntry) {
        entries.append(entry)                       // oldest first, like a paper tape
        if entries.count > limit { entries.removeFirst(entries.count - limit) }
        save()
    }

    func remove(_ entry: TapeEntry) {
        entries.removeAll { $0.id == entry.id }
        save()
    }

    func clear() {
        entries.removeAll()
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(entries) { UserDefaults.standard.set(data, forKey: key) }
    }
}

// MARK: - Shared expression editing helpers

private func isDigit(_ c: Character) -> Bool { c >= "0" && c <= "9" }

// MARK: - Basic & Scientific calculator

final class CalculatorModel: ObservableObject {
    @Published private(set) var expression = ""
    @Published private(set) var evaluated = false
    @Published private(set) var resultText = "0"
    @Published private(set) var lastExpression = ""
    @Published private(set) var errorMessage: String?
    @Published var angleMode: AngleMode = .degrees
    @Published var secondFunctions = false
    private(set) var lastValue: Double = 0

    var tape: TapeStore?
    var mode: CalcMode = .basic

    static let binaryOps = ["+", "−", "×", "÷", "^", " mod ", " nCr ", " nPr "]
    /// Removed as one unit by backspace (longest first).
    private static let units = [
        "asinh(", "acosh(", "atanh(", "^(−1)", "×10^(", "log2(", "asin(", "acos(", "atan(", "sinh(",
        "cosh(", "tanh(", "^(1÷", " mod ", " nCr ", " nPr ", "abs(", "sin(", "cos(", "tan(", "log(",
        "10^(", "Ans", "e^(", "ln(", "√(", "∛("
    ]

    private var evaluator: DecimalEvaluator { DecimalEvaluator(angleMode: angleMode, ans: lastValue) }

    // Display

    var mainText: String {
        if evaluated { return resultText }
        return expression.isEmpty ? "0" : expression
    }

    var secondaryText: String {
        if let errorMessage { return errorMessage }
        if evaluated { return lastExpression + " =" }
        if let preview { return "= " + preview }
        return " "
    }

    private var preview: String? {
        guard !expression.isEmpty, Double(expression) == nil,
              let v = try? evaluator.evaluate(closedExpression) else { return nil }
        return NumberText.display(v)
    }

    private var trailingOp: String? { Self.binaryOps.first { expression.hasSuffix($0) } }

    private var endsWithOperatorOrOpen: Bool {
        expression.isEmpty || trailingOp != nil || expression.hasSuffix("(")
    }

    private var trailingNumber: String {
        String(expression.reversed().prefix { isDigit($0) || $0 == "." }.reversed())
    }

    private var openParens: Int {
        expression.filter { $0 == "(" }.count - expression.filter { $0 == ")" }.count
    }

    /// Expression with dangling operators removed and parentheses closed.
    var closedExpression: String {
        var expr = expression
        while true {
            if let op = Self.binaryOps.first(where: { expr.hasSuffix($0) }) { expr.removeLast(op.count); continue }
            if expr.hasSuffix("(") {
                expr.removeLast()
                // drop the function name or snippet the parenthesis belonged to ("sin(", "e^(", "×10^(")
                if let unit = Self.units.first(where: { $0.hasSuffix("(") && expr.hasSuffix(String($0.dropLast())) }) {
                    expr.removeLast(unit.count - 1)
                }
                continue
            }
            break
        }
        let open = expr.filter { $0 == "(" }.count - expr.filter { $0 == ")" }.count
        if open > 0 { expr += String(repeating: ")", count: open) }
        return expr
    }

    private func begin(continueWithResult: Bool) {
        errorMessage = nil
        if evaluated {
            expression = continueWithResult ? NumberText.entry(lastValue) : ""
            evaluated = false
        }
    }

    // Input

    func digit(_ d: Character) {
        begin(continueWithResult: false)
        let number = trailingNumber
        if number.filter({ $0 != "." }).count >= 16 { return }
        if number == "0" { expression.removeLast() }
        expression.append(d)
    }

    func decimalPoint() {
        begin(continueWithResult: false)
        let number = trailingNumber
        if number.contains(".") { return }
        expression += number.isEmpty ? "0." : "."
    }

    /// "+", "−", "×", "÷", "^", " mod ", " nCr ", " nPr "
    func binaryOperator(_ op: String) {
        begin(continueWithResult: true)
        if expression.isEmpty {
            expression = op == "−" ? "−" : "0" + op
            return
        }
        if let current = trailingOp {
            if op == "−" && current != "−" && current != "+" { expression += op; return }   // 6×−2
            while let t = trailingOp { expression.removeLast(t.count) }
            expression += expression.isEmpty ? (op == "−" ? "−" : "0" + op) : op
            return
        }
        if expression.hasSuffix("(") {
            if op == "−" { expression += op }
            return
        }
        expression += op
    }

    /// "!", "%", "^2", "^3", "^(−1)", and operator-like snippets "×10^(" (EE), "^(1÷" (ʸ√x)
    func postfix(_ text: String) {
        begin(continueWithResult: true)
        if expression.isEmpty { expression = "0" }
        if endsWithOperatorOrOpen { return }
        expression += text
    }

    /// Functions such as "sin", "ln", "√" → "sin(".
    func function(_ name: String) {
        begin(continueWithResult: false)
        expression += name + "("
    }

    /// Constants and value snippets: "π", "e", "Ans", "e^(", "10^(", random numbers.
    func insert(_ text: String) {
        begin(continueWithResult: false)
        if let last = expression.last, isDigit(last) || last == ".",
           let first = text.first, isDigit(first) || first == "−" {
            expression += "×"
        }
        expression += text
    }

    func openParen() {
        begin(continueWithResult: false)
        expression += "("
    }

    func closeParen() {
        errorMessage = nil
        guard !evaluated, openParens > 0, !endsWithOperatorOrOpen else { return }
        expression += ")"
    }

    func toggleSign() {
        begin(continueWithResult: true)
        let number = trailingNumber
        if number.isEmpty {
            if expression.hasSuffix("−") {
                let rest = String(expression.dropLast())
                if rest.isEmpty || Self.binaryOps.contains(where: { rest.hasSuffix($0) }) || rest.hasSuffix("(") {
                    expression = rest
                    return
                }
            }
            if endsWithOperatorOrOpen { expression += "−" }
            return
        }
        let start = expression.index(expression.endIndex, offsetBy: -number.count)
        if start > expression.startIndex {
            let minus = expression.index(before: start)
            if expression[minus] == "−" {
                let before = String(expression[..<minus])
                if before.isEmpty || Self.binaryOps.contains(where: { before.hasSuffix($0) }) || before.hasSuffix("(") {
                    expression.remove(at: minus)
                    return
                }
            }
        }
        expression.insert("−", at: start)
    }

    func clear() {
        expression = ""
        evaluated = false
        errorMessage = nil
        resultText = "0"
    }

    func backspace() {
        errorMessage = nil
        if evaluated { clear(); return }
        guard !expression.isEmpty else { return }
        if let unit = Self.units.first(where: { expression.hasSuffix($0) }) {
            expression.removeLast(unit.count)
        } else {
            expression.removeLast()
        }
    }

    func equals() {
        guard !evaluated else { return }
        let expr = closedExpression
        guard !expr.isEmpty, expr != "−" else { return }
        do {
            let v = try evaluator.evaluate(expr)
            lastValue = v
            lastExpression = expr
            resultText = NumberText.display(v)
            evaluated = true
            errorMessage = nil
            tape?.add(TapeEntry(mode: mode, expression: expr, result: resultText, decimalValue: v))
        } catch let e as CalcError {
            errorMessage = e.message
        } catch {
            errorMessage = "Error"
        }
    }

    func toggleAngle() { angleMode = angleMode == .degrees ? .radians : .degrees }

    /// Puts a value from the tape (or clipboard) into the expression.
    func insertValue(_ value: Double) {
        let text = NumberText.entry(value)
        if evaluated || expression.isEmpty {
            evaluated = false
            errorMessage = nil
            expression = text
        } else if endsWithOperatorOrOpen {
            expression += value < 0 ? "(\(text))" : text
        } else {
            expression = text
        }
    }

    var copyText: String {
        if evaluated { return NumberText.raw(lastValue) }
        if let v = try? evaluator.evaluate(closedExpression) { return NumberText.raw(v) }
        return expression
    }
}

// MARK: - Computing (programmer) calculator

final class ProgrammerModel: ObservableObject {
    @Published private(set) var base: NumberBase = .dec
    @Published private(set) var expression = ""
    @Published private(set) var evaluated = false
    @Published private(set) var lastExpression = ""
    @Published private(set) var errorMessage: String?
    private(set) var lastValue: Int64 = 0

    var tape: TapeStore?

    static let binaryOps = [" << ", " >> ", " rol ", " ror ", " mod ", " & ", " | ", " ^ ", "+", "−", "×", "÷"]

    init() {
        if let raw = UserDefaults.standard.object(forKey: "MenuCalc.base") as? Int, let b = NumberBase(rawValue: raw) {
            base = b
        }
    }

    private var evaluator: ProgrammerEvaluator { ProgrammerEvaluator(base: base, ans: lastValue) }

    /// Current value (result, or live value of what's typed).
    var currentValue: Int64? {
        if evaluated { return lastValue }
        if expression.isEmpty { return 0 }
        return try? evaluator.evaluate(closedExpression)
    }

    var mainText: String {
        if evaluated { return NumberText.integerDisplay(lastValue, base: base) }
        return expression.isEmpty ? "0" : expression
    }

    var secondaryText: String {
        if let errorMessage { return errorMessage }
        if evaluated { return lastExpression + " =" }
        if !expression.isEmpty, trailingNumber != expression, let v = currentValue {
            return "= " + NumberText.integerDisplay(v, base: base)
        }
        return " "
    }

    private var trailingOp: String? { Self.binaryOps.first { expression.hasSuffix($0) } }
    private var endsWithOperatorOrOpen: Bool {
        expression.isEmpty || trailingOp != nil || expression.hasSuffix("(") || expression.hasSuffix("~")
    }
    private var trailingNumber: String {
        String(expression.reversed().prefix { $0.isASCII && $0.hexDigitValue != nil && !$0.isLowercase }.reversed())
    }

    var closedExpression: String {
        var expr = expression
        while true {
            if let op = Self.binaryOps.first(where: { expr.hasSuffix($0) }) { expr.removeLast(op.count); continue }
            if expr.hasSuffix("(") || expr.hasSuffix("~") { expr.removeLast(); continue }
            break
        }
        let open = expr.filter { $0 == "(" }.count - expr.filter { $0 == ")" }.count
        if open > 0 { expr += String(repeating: ")", count: open) }
        return expr
    }

    private func begin(continueWithResult: Bool) {
        errorMessage = nil
        if evaluated {
            expression = continueWithResult ? NumberText.integerEntry(lastValue, base: base) : ""
            evaluated = false
        }
    }

    func setBase(_ newBase: NumberBase) {
        guard newBase != base else { return }
        let value = currentValue
        if !evaluated {
            if let value, !expression.isEmpty {
                expression = NumberText.integerEntry(value, base: newBase)   // convert what's typed
            } else {
                expression = ""
            }
        }
        base = newBase
        errorMessage = nil
        UserDefaults.standard.set(newBase.rawValue, forKey: "MenuCalc.base")
    }

    func digit(_ d: Character) {
        guard base.allows(d) else { return }
        begin(continueWithResult: false)
        if expression.hasSuffix(")") { expression += "×" }
        let number = trailingNumber
        if number.count >= base.maxDigits { return }
        if number == "0" { expression.removeLast() }
        expression.append(d)
    }

    func digits(_ text: String) { for c in text { digit(c) } }

    func binaryOperator(_ op: String) {
        begin(continueWithResult: true)
        if expression.isEmpty {
            expression = op == "−" ? "−" : "0" + op
            return
        }
        if let current = trailingOp {
            if op == "−" && current != "−" && current != "+" { expression += op; return }
            while let t = trailingOp { expression.removeLast(t.count) }
            expression += expression.isEmpty ? (op == "−" ? "−" : "0" + op) : op
            return
        }
        if expression.hasSuffix("(") || expression.hasSuffix("~") {
            if op == "−" { expression += op }
            return
        }
        expression += op
    }

    /// NOT: applies to what follows, or to the whole current value.
    func not() {
        begin(continueWithResult: true)
        if endsWithOperatorOrOpen {
            expression += "~"
        } else {
            expression = "~(" + expression + ")"
        }
    }

    func toggleSign() {
        begin(continueWithResult: true)
        if expression.isEmpty { expression = "−"; return }
        if endsWithOperatorOrOpen { expression += "−"; return }
        expression = "−(" + expression + ")"
    }

    func openParen() {
        begin(continueWithResult: false)
        if let last = expression.last, last == ")" || (last.isASCII && last.hexDigitValue != nil && !last.isLowercase) {
            expression += "×"
        }
        expression += "("
    }

    func closeParen() {
        errorMessage = nil
        let open = expression.filter { $0 == "(" }.count - expression.filter { $0 == ")" }.count
        guard !evaluated, open > 0, !endsWithOperatorOrOpen else { return }
        expression += ")"
    }

    func insertAns() {
        begin(continueWithResult: false)
        if !endsWithOperatorOrOpen { expression += "×" }
        expression += "Ans"
    }

    func clear() {
        expression = ""
        evaluated = false
        errorMessage = nil
    }

    func backspace() {
        errorMessage = nil
        if evaluated { clear(); return }
        guard !expression.isEmpty else { return }
        if let unit = (Self.binaryOps + ["Ans"]).first(where: { expression.hasSuffix($0) }) {
            expression.removeLast(unit.count)
        } else {
            expression.removeLast()
        }
    }

    func equals() {
        guard !evaluated else { return }
        let expr = closedExpression
        guard !expr.isEmpty, expr != "−" else { return }
        do {
            let v = try evaluator.evaluate(expr)
            lastValue = v
            lastExpression = expr
            evaluated = true
            errorMessage = nil
            let result = NumberText.integerDisplay(v, base: base) + (base == .dec ? "" : "  (\(base.label))")
            tape?.add(TapeEntry(mode: .computing, expression: expr + (base == .dec ? "" : "  [\(base.label)]"),
                                result: result, integerValue: v))
        } catch let e as CalcError {
            errorMessage = e.message
        } catch {
            errorMessage = "Error"
        }
    }

    func insertValue(_ v: Int64) {
        let text = NumberText.integerEntry(v, base: base)
        if evaluated || expression.isEmpty || !endsWithOperatorOrOpen {
            evaluated = false
            errorMessage = nil
            expression = text
        } else {
            expression += text
        }
    }

    var copyText: String {
        guard let v = currentValue else { return expression }
        return NumberText.integerEntry(v, base: base).replacingOccurrences(of: "−", with: "-")
    }
}

// MARK: - App state

final class AppState: ObservableObject {
    @Published var mode: CalcMode {
        didSet {
            UserDefaults.standard.set(mode.rawValue, forKey: "MenuCalc.mode")
            calculator.mode = mode
        }
    }
    @Published var showTape: Bool {
        didSet { UserDefaults.standard.set(showTape, forKey: "MenuCalc.showTape") }
    }
    @Published var theme: Theme {
        didSet { UserDefaults.standard.set(theme.rawValue, forKey: "MenuCalc.theme") }
    }
    @Published var showInDock: Bool {
        didSet { UserDefaults.standard.set(showInDock, forKey: "MenuCalc.showInDock") }
    }
    @Published var showCalendar: Bool {
        didSet { UserDefaults.standard.set(showCalendar, forKey: "MenuCalc.showCalendar") }
    }
    /// Where the calendar is drawn (window coordinates, top-left origin), for trackpad/mouse scrolling.
    var calendarFrame: CGRect = .zero
    let calendarModel = CalendarModel()

    let tape = TapeStore()
    let calculator = CalculatorModel()
    let programmer = ProgrammerModel()

    init() {
        let d = UserDefaults.standard
        let savedMode = d.string(forKey: "MenuCalc.mode").flatMap(CalcMode.init(rawValue:)) ?? .basic
        mode = savedMode
        showTape = d.object(forKey: "MenuCalc.showTape") as? Bool ?? false
        theme = d.string(forKey: "MenuCalc.theme").flatMap(Theme.init(rawValue:)) ?? .system
        showInDock = d.bool(forKey: "MenuCalc.showInDock")
        showCalendar = d.object(forKey: "MenuCalc.showCalendar") as? Bool ?? true
        calculator.tape = tape
        calculator.mode = savedMode
        programmer.tape = tape
    }

    /// Clicking a tape entry reuses its result.
    func use(_ entry: TapeEntry) {
        if mode == .computing {
            if let v = entry.integerValue { programmer.insertValue(v) }
            else if let d = entry.decimalValue, d.isFinite, abs(d) < 9.2e18 { programmer.insertValue(Int64(d.rounded(.towardZero))) }
        } else {
            if let d = entry.decimalValue { calculator.insertValue(d) }
            else if let v = entry.integerValue { calculator.insertValue(Double(v)) }
        }
    }
}

// MARK: - Calendar

/// Three-month calendar strip: previous, current (center) and next month.
final class CalendarModel: ObservableObject {
    @Published private(set) var year: Int
    @Published private(set) var month: Int          // center month, 1...12
    let calendar: Calendar

    struct MonthInfo: Identifiable {
        let year: Int
        let month: Int
        let firstWeekday: Int      // weekday of day 1 (1 = Sunday … 7 = Saturday)
        let leadingBlanks: Int     // empty cells before day 1
        let dayCount: Int
        var id: Int { year * 12 + month }

        /// Weekday (1 = Sunday … 7 = Saturday) of a day in this month.
        func weekday(of day: Int) -> Int { (firstWeekday - 1 + day - 1) % 7 + 1 }
    }

    init(calendar base: Calendar = .current, today: Date = Date()) {
        var cal = Calendar(identifier: .gregorian)
        cal.locale = base.locale
        cal.timeZone = base.timeZone
        cal.firstWeekday = base.firstWeekday
        calendar = cal
        let c = cal.dateComponents([.year, .month], from: today)
        year = c.year ?? 2026
        month = c.month ?? 1
    }

    private static let range = (1 * 12)...(9999 * 12 + 11)

    func shift(by months: Int) {
        let total = min(max(year * 12 + (month - 1) + months, Self.range.lowerBound), Self.range.upperBound)
        year = total / 12
        month = total % 12 + 1
    }

    func setYear(_ y: Int) { year = min(max(y, 1), 9999) }

    func goToToday(_ today: Date = Date()) {
        let c = calendar.dateComponents([.year, .month], from: today)
        year = c.year ?? year
        month = c.month ?? month
    }

    func info(offset: Int) -> MonthInfo {
        let total = year * 12 + (month - 1) + offset
        return info(year: total / 12, month: total % 12 + 1)
    }

    func info(year: Int, month: Int) -> MonthInfo {
        let first = calendar.date(from: DateComponents(year: year, month: month, day: 1)) ?? Date()
        let weekday = calendar.component(.weekday, from: first)
        let days = calendar.range(of: .day, in: .month, for: first)?.count ?? 30
        let blanks = (weekday - calendar.firstWeekday + 7) % 7
        return MonthInfo(year: year, month: month, firstWeekday: weekday, leadingBlanks: blanks, dayCount: days)
    }

    /// One-letter weekday headings in display order, with their weekday numbers.
    var weekdayHeadings: [(letter: String, weekday: Int)] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols    // ["S", "M", "T", …], Sunday first
        return (0..<7).map { i in
            let weekday = (calendar.firstWeekday - 1 + i) % 7 + 1
            return (String(symbols[weekday - 1].prefix(1)), weekday)
        }
    }

    func monthName(_ month: Int) -> String {
        let names = calendar.standaloneMonthSymbols
        return names[(month - 1) % names.count]
    }

    func isToday(year: Int, month: Int, day: Int, now: Date = Date()) -> Bool {
        let c = calendar.dateComponents([.year, .month, .day], from: now)
        return c.year == year && c.month == month && c.day == day
    }
}
