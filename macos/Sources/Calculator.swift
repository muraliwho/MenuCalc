import Foundation
import Combine

enum CalcError: Error {
    case syntax, divideByZero, overflow

    var message: String {
        switch self {
        case .syntax: return "Error"
        case .divideByZero: return "Cannot divide by zero"
        case .overflow: return "Too large"
        }
    }
}

/// Simple calculator: builds an expression like "12+3×4" and evaluates it with
/// normal precedence (× and ÷ before + and −). Percent works like a desk calculator:
/// 200+10% = 220, 200−10% = 180, 50×10% = 5, 10% = 0.1.
final class CalculatorModel: ObservableObject {
    @Published private(set) var expression = ""
    @Published private(set) var resultText = "0"
    @Published private(set) var lastExpression = ""
    @Published private(set) var evaluated = false
    @Published private(set) var errorMessage: String?
    private(set) var lastValue: Double = 0

    static let operators: Set<Character> = ["+", "−", "×", "÷"]
    private static let maxDigits = 15

    // MARK: Display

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
        let expr = trimmedExpression
        guard expr.dropFirst().contains(where: { Self.operators.contains($0) }) || expr.contains("%"),
              let value = try? Self.evaluate(expr) else { return nil }
        return NumberText.display(value)
    }

    private var trimmedExpression: String {
        var expr = expression
        while let last = expr.last, Self.operators.contains(last) { expr.removeLast() }
        return expr
    }

    private var trailingNumber: String {
        String(expression.reversed().prefix { ($0 >= "0" && $0 <= "9") || $0 == "." }.reversed())
    }

    private var lastIsOperand: Bool {
        guard let last = expression.last else { return false }
        return (last >= "0" && last <= "9") || last == "." || last == "%"
    }

    // MARK: Input

    private func begin(continueWithResult: Bool) {
        errorMessage = nil
        if evaluated {
            expression = continueWithResult ? NumberText.entry(lastValue) : ""
            evaluated = false
        }
    }

    func digit(_ d: Character) {
        begin(continueWithResult: false)
        if expression.last == "%" { return }
        let number = trailingNumber
        if number.filter({ $0 != "." }).count >= Self.maxDigits { return }
        if number == "0" { expression.removeLast() }       // no leading zeros
        expression.append(d)
    }

    func decimalPoint() {
        begin(continueWithResult: false)
        if expression.last == "%" { return }
        let number = trailingNumber
        if number.contains(".") { return }
        expression += number.isEmpty ? "0." : "."
    }

    func operation(_ op: Character) {
        begin(continueWithResult: true)
        if expression.isEmpty {
            expression = op == "−" ? "−" : "0" + String(op)
            return
        }
        if let last = expression.last, Self.operators.contains(last) {
            // Allow a negative number after × or ÷ (e.g. 6×−2); otherwise replace the operator.
            if op == "−" && (last == "×" || last == "÷") {
                expression.append(op)
                return
            }
            while let l = expression.last, Self.operators.contains(l) { expression.removeLast() }
            if expression.isEmpty {
                expression = op == "−" ? "−" : "0" + String(op)
                return
            }
        }
        expression.append(op)
    }

    func percent() {
        begin(continueWithResult: true)
        guard let last = expression.last, (last >= "0" && last <= "9") || last == "." else { return }
        expression.append("%")
    }

    func toggleSign() {
        begin(continueWithResult: true)
        if expression.isEmpty { expression = "−"; return }
        if expression == "−" { expression = ""; return }
        var end = expression.endIndex
        if expression.last == "%" { end = expression.index(before: end) }
        let body = expression[..<end]
        let digits = body.reversed().prefix { ($0 >= "0" && $0 <= "9") || $0 == "." }.count
        guard digits > 0 else {
            if let last = expression.last, last == "×" || last == "÷" { expression.append("−") }
            return
        }
        let start = expression.index(end, offsetBy: -digits)
        if start > expression.startIndex {
            let minus = expression.index(before: start)
            if expression[minus] == "−" {
                let before = expression[..<minus]
                if before.isEmpty || Self.operators.contains(before.last!) {
                    expression.remove(at: minus)          // remove a negative sign
                    return
                }
            }
        }
        expression.insert("−", at: start)
    }

    func clear() {
        expression = ""
        resultText = "0"
        evaluated = false
        errorMessage = nil
    }

    func backspace() {
        errorMessage = nil
        if evaluated { clear(); return }
        if !expression.isEmpty { expression.removeLast() }
    }

    func equals() {
        guard !evaluated else { return }
        let expr = trimmedExpression
        guard !expr.isEmpty, expr != "−" else { return }
        do {
            let value = try Self.evaluate(expr)
            lastValue = value
            lastExpression = expr
            resultText = NumberText.display(value)
            evaluated = true
            errorMessage = nil
        } catch let error as CalcError {
            errorMessage = error.message
        } catch {
            errorMessage = "Error"
        }
    }

    /// Number to copy: the result, or the live value of what's typed.
    var copyText: String {
        if evaluated { return NumberText.raw(lastValue) }
        if let value = try? Self.evaluate(trimmedExpression) { return NumberText.raw(value) }
        return expression
    }

    /// Pastes a plain number (e.g. "1,234.5" or "-7").
    func paste(_ text: String) {
        let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: "$", with: "")
        guard let value = Double(cleaned), value.isFinite else { return }
        begin(continueWithResult: false)
        if lastIsOperand { expression.append("×") }
        expression += NumberText.entry(value)
    }

    // MARK: Evaluation

    static func evaluate(_ input: String) throws -> Double {
        let chars = Array(input.replacingOccurrences(of: ",", with: ""))
        var i = 0
        var numbers: [Double] = []
        var isPercent: [Bool] = []
        var ops: [Character] = []

        func isDigit(_ c: Character) -> Bool { c >= "0" && c <= "9" }

        func readNumber() throws {
            var sign = 1.0
            while i < chars.count, chars[i] == "−" || chars[i] == "-" { sign = -sign; i += 1 }
            var text = ""
            while i < chars.count, isDigit(chars[i]) || chars[i] == "." { text.append(chars[i]); i += 1 }
            if i < chars.count, chars[i] == "E" {                 // 1.5E-12 from earlier results
                var k = i + 1
                var exponent = "e"
                if k < chars.count, chars[k] == "−" || chars[k] == "-" || chars[k] == "+" {
                    exponent.append(chars[k] == "+" ? "+" : "-"); k += 1
                }
                var digits = ""
                while k < chars.count, isDigit(chars[k]) { digits.append(chars[k]); k += 1 }
                if !digits.isEmpty { text += exponent + digits; i = k }
            }
            guard !text.isEmpty, text != ".", let value = Double(text) else { throw CalcError.syntax }
            numbers.append(sign * value)
            if i < chars.count, chars[i] == "%" { isPercent.append(true); i += 1 } else { isPercent.append(false) }
        }

        try readNumber()
        while i < chars.count {
            switch chars[i] {
            case "+": ops.append("+")
            case "−", "-": ops.append("−")
            case "×", "*", "x": ops.append("×")
            case "÷", "/": ops.append("÷")
            default: throw CalcError.syntax
            }
            i += 1
            try readNumber()
        }

        var sum = 0.0
        var term = isPercent[0] ? numbers[0] / 100 : numbers[0]
        for (k, op) in ops.enumerated() {
            let n = numbers[k + 1]
            let pct = isPercent[k + 1]
            switch op {
            case "×":
                term *= pct ? n / 100 : n
            case "÷":
                let divisor = pct ? n / 100 : n
                guard divisor != 0 else { throw CalcError.divideByZero }
                term /= divisor
            default:
                sum += term
                let value = pct ? sum * n / 100 : n
                term = (op == "+") ? value : -value
            }
        }
        let result = sum + term
        guard result.isFinite else { throw CalcError.overflow }
        return result == 0 ? 0 : result     // no "-0"
    }
}

/// Number formatting.
enum NumberText {
    /// Plain form: "1234.5", "1.5E-12".
    static func raw(_ value: Double) -> String {
        guard value.isFinite else { return "Error" }
        if value == 0 { return "0" }
        let s = String(format: "%.15g", value)
        guard let e = s.firstIndex(of: "e") else { return s }
        let mantissa = String(s[..<e])
        let exponent = Int(s[s.index(after: e)...]) ?? 0
        return "\(mantissa)E\(exponent)"
    }

    /// Form used inside an expression (display minus sign).
    static func entry(_ value: Double) -> String {
        raw(value).replacingOccurrences(of: "-", with: "−")
    }

    /// Grouped for display: "1,234,567.89".
    static func display(_ value: Double) -> String {
        let r = raw(value)
        if r.contains("E") || r == "Error" { return r.replacingOccurrences(of: "-", with: "−") }
        var body = Substring(r)
        var sign = ""
        if body.hasPrefix("-") { sign = "−"; body = body.dropFirst() }
        let parts = body.split(separator: ".", omittingEmptySubsequences: false)
        var grouped = ""
        for (index, ch) in parts[0].reversed().enumerated() {
            if index > 0 && index % 3 == 0 { grouped.append(",") }
            grouped.append(ch)
        }
        return sign + String(grouped.reversed()) + (parts.count > 1 ? "." + parts[1] : "")
    }
}
