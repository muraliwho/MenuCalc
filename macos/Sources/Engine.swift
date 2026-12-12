import Foundation

enum AngleMode: String, Codable {
    case degrees = "DEG"
    case radians = "RAD"
}

enum CalcError: Error {
    case syntax, mismatchedParens, divideByZero, domain, overflow, invalidDigit

    var message: String {
        switch self {
        case .syntax: return "Error"
        case .mismatchedParens: return "Check parentheses"
        case .divideByZero: return "Cannot divide by zero"
        case .domain: return "Not defined"
        case .overflow: return "Too large"
        case .invalidDigit: return "Invalid digit for this base"
        }
    }
}

// MARK: - Decimal / scientific evaluator

/// Recursive-descent evaluator for Basic and Scientific modes.
///   expression := term (('+' | '−') term)*            (200+10% = 220)
///   term       := unary (('×' | '÷' | mod | nCr | nPr) unary | implicit ×)*
///   unary      := ('−' | '+') unary | power
///   power      := postfix ('^' unary)?                 (right associative)
///   postfix    := primary ('!' | '%')*
///   primary    := number | constant | function '(' expression ')' | '(' expression ')'
struct DecimalEvaluator {
    var angleMode: AngleMode = .degrees
    var ans: Double = 0

    enum Token: Equatable {
        case number(Double)
        case op(Character)          // + - * / ^  m(od) C(nCr) P(nPr)
        case lparen, rparen
        case postfix(Character)     // ! %
        case ident(String)
    }

    /// Longest first, so "asinh" wins over "asin" and "sin".
    static let words: [String] = [
        "asinh", "acosh", "atanh", "asin", "acos", "atan", "sinh", "cosh", "tanh",
        "log2", "sqrt", "cbrt", "nCr", "nPr", "mod", "sin", "cos", "tan", "log", "abs", "exp", "Ans",
        "ln", "pi", "π", "√", "∛", "e"
    ]

    func evaluate(_ input: String) throws -> Double {
        let tokens = try Self.tokenize(input)
        guard !tokens.isEmpty else { throw CalcError.syntax }
        var parser = Parser(tokens: tokens, angleMode: angleMode, ans: ans)
        let value = try parser.expression()
        if parser.pos < tokens.count {
            if tokens[parser.pos] == .rparen { throw CalcError.mismatchedParens }
            throw CalcError.syntax
        }
        if value.isNaN { throw CalcError.domain }
        if value.isInfinite { throw CalcError.overflow }
        return value == 0 ? 0 : value
    }

    static func isDigit(_ c: Character) -> Bool { c >= "0" && c <= "9" }

    static func tokenize(_ input: String) throws -> [Token] {
        let chars = Array(input)
        var tokens: [Token] = []
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if c == " " || c == "," { i += 1; continue }
            if isDigit(c) || c == "." {
                var j = i
                var text = ""
                while j < chars.count, isDigit(chars[j]) || chars[j] == "." { text.append(chars[j]); j += 1 }
                if j < chars.count, chars[j] == "E" {
                    var k = j + 1
                    var exponent = "e"
                    if k < chars.count, chars[k] == "+" || chars[k] == "-" || chars[k] == "−" {
                        exponent.append(chars[k] == "+" ? "+" : "-"); k += 1
                    }
                    var digits = ""
                    while k < chars.count, isDigit(chars[k]) { digits.append(chars[k]); k += 1 }
                    if !digits.isEmpty { text += exponent + digits; j = k }
                }
                guard text != ".", let value = Double(text) else { throw CalcError.syntax }
                tokens.append(.number(value))
                i = j
                continue
            }
            switch c {
            case "+": tokens.append(.op("+")); i += 1; continue
            case "-", "−": tokens.append(.op("-")); i += 1; continue
            case "*", "×", "x": tokens.append(.op("*")); i += 1; continue
            case "/", "÷": tokens.append(.op("/")); i += 1; continue
            case "^": tokens.append(.op("^")); i += 1; continue
            case "(": tokens.append(.lparen); i += 1; continue
            case ")": tokens.append(.rparen); i += 1; continue
            case "!", "%": tokens.append(.postfix(c)); i += 1; continue
            default: break
            }
            guard let word = words.first(where: { w in
                let wc = Array(w)
                return i + wc.count <= chars.count && Array(chars[i..<(i + wc.count)]) == wc
            }) else { throw CalcError.syntax }
            switch word {
            case "mod": tokens.append(.op("m"))
            case "nCr": tokens.append(.op("C"))
            case "nPr": tokens.append(.op("P"))
            default: tokens.append(.ident(word))
            }
            i += word.count
        }
        return tokens
    }

    struct Parser {
        let tokens: [Token]
        var pos = 0
        let angleMode: AngleMode
        let ans: Double

        init(tokens: [Token], angleMode: AngleMode, ans: Double) {
            self.tokens = tokens
            self.angleMode = angleMode
            self.ans = ans
        }

        func peek() -> Token? { pos < tokens.count ? tokens[pos] : nil }
        mutating func next() -> Token? {
            guard pos < tokens.count else { return nil }
            pos += 1
            return tokens[pos - 1]
        }

        mutating func expression() throws -> Double {
            var value = try term()
            while let t = peek(), case .op(let o) = t, o == "+" || o == "-" {
                pos += 1
                var rhs = try term()
                if pos > 0, tokens[pos - 1] == .postfix("%") { rhs *= value }   // 200+10% = 220
                value = (o == "+") ? value + rhs : value - rhs
            }
            return value
        }

        mutating func term() throws -> Double {
            var value = try unary()
            while let t = peek() {
                if case .op(let o) = t, "*/mCP".contains(o) {
                    pos += 1
                    let rhs = try unary()
                    switch o {
                    case "*": value *= rhs
                    case "/":
                        guard rhs != 0 else { throw CalcError.divideByZero }
                        value /= rhs
                    case "m":
                        guard rhs != 0 else { throw CalcError.divideByZero }
                        value = value - rhs * (value / rhs).rounded(.down)     // mathematical modulo
                    case "C": value = try combinations(value, rhs, ordered: false)
                    default: value = try combinations(value, rhs, ordered: true)
                    }
                } else if startsOperand(t) {
                    value *= try power()                                          // 2π, 3(4), 2sin(30)
                } else {
                    break
                }
            }
            return value
        }

        func startsOperand(_ t: Token) -> Bool {
            switch t {
            case .number, .lparen, .ident: return true
            default: return false
            }
        }

        mutating func unary() throws -> Double {
            if let t = peek(), case .op(let o) = t, o == "-" || o == "+" {
                pos += 1
                let v = try unary()
                return o == "-" ? -v : v
            }
            return try power()
        }

        mutating func power() throws -> Double {
            let base = try postfix()
            if let t = peek(), t == .op("^") {
                pos += 1
                return pow(base, try unary())
            }
            return base
        }

        mutating func postfix() throws -> Double {
            var v = try primary()
            while let t = peek(), case .postfix(let p) = t {
                pos += 1
                if p == "!" { v = try factorial(v) } else { v /= 100 }
            }
            return v
        }

        mutating func primary() throws -> Double {
            guard let t = next() else { throw CalcError.syntax }
            switch t {
            case .number(let v):
                return v
            case .lparen:
                let v = try expression()
                guard next() == .rparen else { throw CalcError.mismatchedParens }
                return v
            case .ident(let name):
                switch name {
                case "π", "pi": return .pi
                case "e": return M_E
                case "Ans": return ans
                default: break
                }
                let arg: Double
                if peek() == .lparen {
                    pos += 1
                    arg = try expression()
                    guard next() == .rparen else { throw CalcError.mismatchedParens }
                } else {
                    arg = try power()
                }
                return try apply(name, arg)
            default:
                throw CalcError.syntax
            }
        }

        private func rad(_ x: Double) -> Double { angleMode == .degrees ? x * .pi / 180 : x }
        private func deg(_ x: Double) -> Double { angleMode == .degrees ? x * 180 / .pi : x }
        private func clean(_ x: Double) -> Double { abs(x) < 1e-12 ? 0 : x }

        func apply(_ name: String, _ x: Double) throws -> Double {
            switch name {
            case "sin": return clean(sin(rad(x)))
            case "cos": return clean(cos(rad(x)))
            case "tan":
                if angleMode == .degrees, (x - 90).truncatingRemainder(dividingBy: 180) == 0 { throw CalcError.domain }
                return clean(tan(rad(x)))
            case "asin": guard abs(x) <= 1 else { throw CalcError.domain }; return deg(asin(x))
            case "acos": guard abs(x) <= 1 else { throw CalcError.domain }; return deg(acos(x))
            case "atan": return deg(atan(x))
            case "sinh": return sinh(x)
            case "cosh": return cosh(x)
            case "tanh": return tanh(x)
            case "asinh": return asinh(x)
            case "acosh": guard x >= 1 else { throw CalcError.domain }; return acosh(x)
            case "atanh": guard abs(x) < 1 else { throw CalcError.domain }; return atanh(x)
            case "ln": guard x > 0 else { throw CalcError.domain }; return log(x)
            case "log": guard x > 0 else { throw CalcError.domain }; return log10(x)
            case "log2": guard x > 0 else { throw CalcError.domain }; return log2(x)
            case "√", "sqrt": guard x >= 0 else { throw CalcError.domain }; return sqrt(x)
            case "∛", "cbrt": return cbrt(x)
            case "abs": return abs(x)
            case "exp": return exp(x)
            default: throw CalcError.syntax
            }
        }

        func factorial(_ x: Double) throws -> Double {
            if x < 0 && x == x.rounded() { throw CalcError.domain }
            if x > 170 { throw CalcError.overflow }
            if x == x.rounded() {
                var r = 1.0
                var n = 2.0
                while n <= x { r *= n; n += 1 }
                return r
            }
            return tgamma(x + 1)
        }

        func combinations(_ n: Double, _ r: Double, ordered: Bool) throws -> Double {
            guard n >= 0, r >= 0, r <= n, n == n.rounded(), r == r.rounded() else { throw CalcError.domain }
            var result = 1.0
            var i = 0.0
            while i < r {
                result *= (n - i)
                if !ordered { result /= (i + 1) }
                i += 1
            }
            return result.rounded()
        }
    }
}

// MARK: - Programmer (computing) evaluator

enum NumberBase: Int, CaseIterable, Codable, Identifiable {
    case hex = 16, dec = 10, oct = 8, bin = 2
    var id: Int { rawValue }
    var label: String {
        switch self {
        case .hex: return "HEX"
        case .dec: return "DEC"
        case .oct: return "OCT"
        case .bin: return "BIN"
        }
    }
    func allows(_ digit: Character) -> Bool {
        guard let v = digit.hexDigitValue, digit.isASCII, !digit.isLowercase else { return false }
        return v < rawValue
    }
    var maxDigits: Int {
        switch self {
        case .hex: return 16
        case .dec: return 19
        case .oct: return 22
        case .bin: return 64
        }
    }
}

/// 64-bit integer evaluator (two's complement, wrapping arithmetic), C-like precedence:
///   or  := xor ('|' xor)*          xor := and ('^' and)*        and := shift ('&' shift)*
///   shift := add (('<<' | '>>' | rol | ror) add)*
///   add := mul (('+' | '−') mul)*  mul := unary (('×' | '÷' | mod) unary)*
///   unary := ('−' | '~') unary | '(' or ')' | number
struct ProgrammerEvaluator {
    let base: NumberBase
    var ans: Int64 = 0

    enum Token: Equatable {
        case number(Int64)
        case op(String)
        case lparen, rparen
    }

    func evaluate(_ input: String) throws -> Int64 {
        let tokens = try tokenize(input)
        guard !tokens.isEmpty else { throw CalcError.syntax }
        var p = Parser(tokens: tokens)
        let v = try p.or()
        if p.pos < tokens.count {
            throw tokens[p.pos] == .rparen ? CalcError.mismatchedParens : CalcError.syntax
        }
        return v
    }

    func tokenize(_ input: String) throws -> [Token] {
        let chars = Array(input)
        var tokens: [Token] = []
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if c == " " { i += 1; continue }
            if i + 1 < chars.count, (c == "<" && chars[i + 1] == "<") || (c == ">" && chars[i + 1] == ">") {
                tokens.append(.op(String([c, c]))); i += 2; continue
            }
            if let word = ["mod", "rol", "ror", "Ans"].first(where: { w in
                let wc = Array(w)
                return i + wc.count <= chars.count && Array(chars[i..<(i + wc.count)]) == wc
            }) {
                tokens.append(word == "Ans" ? .number(ans) : .op(word))
                i += word.count
                continue
            }
            if c.isASCII, c.hexDigitValue != nil, !c.isLowercase {
                var text = ""
                while i < chars.count, chars[i].isASCII, chars[i].hexDigitValue != nil, !chars[i].isLowercase {
                    guard base.allows(chars[i]) else { throw CalcError.invalidDigit }
                    text.append(chars[i]); i += 1
                }
                tokens.append(.number(try Self.parse(text, base: base)))
                continue
            }
            switch c {
            case "+": tokens.append(.op("+"))
            case "-", "−": tokens.append(.op("-"))
            case "*", "×": tokens.append(.op("*"))
            case "/", "÷": tokens.append(.op("/"))
            case "&", "|", "^", "~": tokens.append(.op(String(c)))
            case "(": tokens.append(.lparen)
            case ")": tokens.append(.rparen)
            default: throw CalcError.syntax
            }
            i += 1
        }
        return tokens
    }

    static func parse(_ text: String, base: NumberBase) throws -> Int64 {
        if base == .dec {
            if let v = Int64(text) { return v }
            if let u = UInt64(text) { return Int64(bitPattern: u) }   // up to 2^64-1 wraps
            throw CalcError.overflow
        }
        guard let u = UInt64(text, radix: base.rawValue) else { throw CalcError.overflow }
        return Int64(bitPattern: u)
    }

    struct Parser {
        let tokens: [Token]
        var pos = 0

        func peekOp() -> String? {
            guard pos < tokens.count, case .op(let o) = tokens[pos] else { return nil }
            return o
        }

        mutating func binary(_ ops: Set<String>, _ operand: (inout Parser) throws -> Int64,
                             _ apply: (String, Int64, Int64) throws -> Int64) throws -> Int64 {
            var v = try operand(&self)
            while let o = peekOp(), ops.contains(o) {
                pos += 1
                let rhs = try operand(&self)
                v = try apply(o, v, rhs)
            }
            return v
        }

        mutating func or() throws -> Int64 { try binary(["|"], { try $0.xor() }) { _, a, b in a | b } }
        mutating func xor() throws -> Int64 { try binary(["^"], { try $0.and() }) { _, a, b in a ^ b } }
        mutating func and() throws -> Int64 { try binary(["&"], { try $0.shift() }) { _, a, b in a & b } }

        mutating func shift() throws -> Int64 {
            try binary(["<<", ">>", "rol", "ror"], { try $0.add() }) { o, a, b in
                let n = Int(truncatingIfNeeded: b)
                let u = UInt64(bitPattern: a)
                switch o {
                case "<<": return n < 0 || n >= 64 ? 0 : a << n
                case ">>": return n < 0 || n >= 64 ? (a < 0 ? -1 : 0) : a >> n
                case "rol":
                    let k = ((n % 64) + 64) % 64
                    return Int64(bitPattern: k == 0 ? u : (u << k) | (u >> (64 - k)))
                default:
                    let k = ((n % 64) + 64) % 64
                    return Int64(bitPattern: k == 0 ? u : (u >> k) | (u << (64 - k)))
                }
            }
        }

        mutating func add() throws -> Int64 {
            try binary(["+", "-"], { try $0.mul() }) { o, a, b in o == "+" ? a &+ b : a &- b }
        }

        mutating func mul() throws -> Int64 {
            try binary(["*", "/", "mod"], { try $0.unary() }) { o, a, b in
                switch o {
                case "*": return a &* b
                default:
                    guard b != 0 else { throw CalcError.divideByZero }
                    if o == "/" { return a.dividedReportingOverflow(by: b).partialValue }
                    return a.remainderReportingOverflow(dividingBy: b).partialValue
                }
            }
        }

        mutating func unary() throws -> Int64 {
            if let o = peekOp(), o == "-" || o == "~" {
                pos += 1
                let v = try unary()
                return o == "-" ? 0 &- v : ~v
            }
            guard pos < tokens.count else { throw CalcError.syntax }
            let t = tokens[pos]
            pos += 1
            switch t {
            case .number(let v): return v
            case .lparen:
                let v = try or()
                guard pos < tokens.count, tokens[pos] == .rparen else { throw CalcError.mismatchedParens }
                pos += 1
                return v
            default: throw CalcError.syntax
            }
        }
    }
}

// MARK: - Formatting

enum NumberText {
    /// Plain decimal: "1234.5", "1.5E-12".
    static func raw(_ value: Double) -> String {
        guard value.isFinite else { return "Error" }
        if value == 0 { return "0" }
        let s = String(format: "%.15g", value)
        guard let e = s.firstIndex(of: "e") else { return s }
        return "\(s[..<e])E\(Int(s[s.index(after: e)...]) ?? 0)"
    }

    /// For inserting into an expression (display minus sign).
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
        return sign + group(String(parts[0]), every: 3, with: ",") + (parts.count > 1 ? "." + parts[1] : "")
    }

    static func group(_ digits: String, every n: Int, with separator: String) -> String {
        var out = ""
        for (i, ch) in digits.reversed().enumerated() {
            if i > 0 && i % n == 0 { out.append(contentsOf: separator.reversed()) }
            out.append(ch)
        }
        return String(out.reversed())
    }

    /// Integer in a base, for re-entry (no grouping). Negative values: decimal "−5", others two's complement.
    static func integerEntry(_ v: Int64, base: NumberBase) -> String {
        if base == .dec { return String(v).replacingOccurrences(of: "-", with: "−") }
        return String(UInt64(bitPattern: v), radix: base.rawValue).uppercased()
    }

    /// Integer in a base, grouped for display.
    static func integerDisplay(_ v: Int64, base: NumberBase) -> String {
        switch base {
        case .dec:
            let s = String(v.magnitude)
            return (v < 0 ? "−" : "") + group(s, every: 3, with: ",")
        case .hex: return group(integerEntry(v, base: .hex), every: 4, with: " ")
        case .oct: return integerEntry(v, base: .oct)
        case .bin: return group(integerEntry(v, base: .bin), every: 4, with: " ")
        }
    }
}
