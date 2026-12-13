import Foundation

/// Command-line checks for the calculator logic (run by test.sh and CI).
@main
struct CalculatorTests {
    nonisolated(unsafe) static var failures = 0

    static func check(_ name: String, _ actual: String, _ expected: String) {
        if actual == expected {
            print("✓ \(name) → \(actual)")
        } else {
            print("✗ \(name): got \(actual), expected \(expected)")
            failures += 1
        }
    }

    static func dec(_ e: String, _ angle: AngleMode = .degrees) -> String {
        do { return NumberText.display(try DecimalEvaluator(angleMode: angle).evaluate(e)) }
        catch let error as CalcError { return "error: \(error.message)" }
        catch { return "error" }
    }

    static func prog(_ e: String, _ base: NumberBase, show: NumberBase? = nil) -> String {
        do { return NumberText.integerDisplay(try ProgrammerEvaluator(base: base).evaluate(e), base: show ?? base) }
        catch let error as CalcError { return "error: \(error.message)" }
        catch { return "error" }
    }

    /// Simulates key presses on the Basic/Scientific model. Tokens are separated by spaces.
    static func keys(_ sequence: String, _ setup: ((CalculatorModel) -> Void)? = nil) -> CalculatorModel {
        let m = CalculatorModel()
        setup?(m)
        for k in sequence.split(separator: " ").map(String.init) {
            switch k {
            case "=": m.equals()
            case ".": m.decimalPoint()
            case "+", "−", "×", "÷", "^": m.binaryOperator(k)
            case "mod", "nCr", "nPr": m.binaryOperator(" \(k) ")
            case "%", "!", "x²": m.postfix(k == "x²" ? "^2" : k)
            case "(": m.openParen()
            case ")": m.closeParen()
            case "±": m.toggleSign()
            case "AC": m.clear()
            case "⌫": m.backspace()
            case "sin", "cos", "tan", "ln", "log", "√", "asin": m.function(k)
            case "π", "e", "Ans": m.insert(k)
            default: for c in k { m.digit(c) }
            }
        }
        return m
    }

    static func main() {
        print("— Basic arithmetic")
        check("2+3×4", dec("2+3×4"), "14")
        check("(2+3)×4", dec("(2+3)×4"), "20")
        check("10−4−3", dec("10−4−3"), "3")
        check("2^3^2", dec("2^3^2"), "512")
        check("−2^2", dec("−2^2"), "−4")
        check("0.1+0.2", dec("0.1+0.2"), "0.3")
        check("200+10%", dec("200+10%"), "220")
        check("200−10%", dec("200−10%"), "180")
        check("50×10%", dec("50×10%"), "5")
        check("1÷0", dec("1÷0"), "error: Cannot divide by zero")
        check("(2+3", dec("(2+3"), "error: Check parentheses")

        print("— Scientific")
        check("sin(30) deg", dec("sin(30)"), "0.5")
        check("cos(π) rad", dec("cos(π)", .radians), "−1")
        check("asin(1) deg", dec("asin(1)"), "90")
        check("tan(90) deg", dec("tan(90)"), "error: Not defined")
        check("√(16)+∛(27)", dec("√(16)+∛(27)"), "7")
        check("ln(e)", dec("ln(e)"), "1")
        check("log(1000)", dec("log(1000)"), "3")
        check("log2(1024)", dec("log2(1024)"), "10")
        check("5!", dec("5!"), "120")
        check("2π", dec("2π"), "6.28318530717959")
        check("27^(1÷3)", dec("27^(1÷3)"), "3")
        check("6×10^(3)", dec("6×10^(3)"), "6,000")
        check("17 mod 5", dec("17 mod 5"), "2")
        check("−7 mod 3", dec("−7 mod 3"), "2")
        check("5 nCr 2", dec("5 nCr 2"), "10")
        check("5 nPr 2", dec("5 nPr 2"), "20")
        check("abs(−4)", dec("abs(−4)"), "4")

        print("— Computing")
        check("FF+1 hex", prog("FF+1", .hex), "100")
        check("1010 & 0110 bin", prog("1010 & 0110", .bin), "10")
        check("1010 | 0110 bin", prog("1010 | 0110", .bin), "1110")
        check("1010 ^ 0110 bin", prog("1010 ^ 0110", .bin), "1100")
        check("~0 hex", prog("~0", .hex), "FFFF FFFF FFFF FFFF")
        check("1 << 10 dec", prog("1 << 10", .dec), "1,024")
        check("256 >> 4 dec", prog("256 >> 4", .dec), "16")
        check("17 mod 5 dec", prog("17 mod 5", .dec), "2")
        check("7÷2 dec", prog("7÷2", .dec), "3")
        check("−1 as hex", prog("−1", .dec, show: .hex), "FFFF FFFF FFFF FFFF")
        check("255 as bin", prog("255", .dec, show: .bin), "1111 1111")
        check("777 oct → dec", prog("777", .oct, show: .dec), "511")
        check("8 in oct", prog("8", .oct), "error: Invalid digit for this base")
        check("(2+3)×4 dec", prog("(2+3)×4", .dec), "20")
        check("1 rol 64", prog("1 rol 64", .dec), "1")
        check("8000000000000000 ror 3F hex", prog("8000000000000000 ror 3F", .hex), "1")

        print("— Key presses")
        check("12 + 7 =", keys("12 + 7 =").mainText, "19")
        check("then × 2 =", keys("12 + 7 = × 2 =").mainText, "38")
        check("( 2 + 3 ) × 4 =", keys("( 2 + 3 ) × 4 =").mainText, "20")
        check("( 2 + 3 =  auto-close", keys("( 2 + 3 =").mainText, "5")
        check("007", keys("007").mainText, "7")
        check("1 . . 5", keys("1 . . 5").mainText, "1.5")
        check("9 + × 3", keys("9 + × 3").mainText, "9×3")
        check("6 × − 2 =", keys("6 × − 2 =").mainText, "−12")
        check("5 ±", keys("5 ±").mainText, "−5")
        check("5 ± ±", keys("5 ± ±").mainText, "5")
        check("8 − 3 ± =", keys("8 − 3 ± =").mainText, "11")
        check("sin 30 =", keys("sin 30 =").mainText, "0.5")
        check("sin ⌫", keys("sin ⌫").mainText, "0")
        check("2 + sin =", keys("2 + sin =").mainText, "2")
        check("17 mod 5 =", keys("17 mod 5 =").mainText, "2")
        check("17 mod ⌫", keys("17 mod ⌫").mainText, "17")
        check("3 x² =", keys("3 x² =").mainText, "9")
        check("preview", keys("2 + 3 × 4").secondaryText, "= 14")
        check("after =", keys("2 + 3 =").secondaryText, "2+3 =")
        check("4 ÷ 0 =", keys("4 ÷ 0 =").secondaryText, "Cannot divide by zero")

        print("— Computing key presses")
        let p = ProgrammerModel()
        p.setBase(.dec)
        p.digits("255"); p.setBase(.hex)
        check("255 → HEX", p.mainText, "FF")
        p.binaryOperator(" & "); p.digits("F0"); p.equals()
        check("FF & F0 =", p.mainText, "F0")
        p.setBase(.bin)
        check("result in BIN", p.mainText, "1111 0000")
        p.not()
        p.equals()
        check("NOT 11110000 (low byte)", String(NumberText.integerDisplay(p.lastValue, base: .hex).suffix(4)), "FF0F")
        p.setBase(.dec); p.clear(); p.digit("2"); p.digit("A")
        check("A ignored in DEC", p.mainText, "2")
        p.setBase(.dec)

        print("— Calendar")
        var sundayFirst = Calendar(identifier: .gregorian)
        sundayFirst.firstWeekday = 1
        sundayFirst.timeZone = TimeZone(identifier: "UTC")!
        let today = sundayFirst.date(from: DateComponents(year: 2026, month: 12, day: 13))!
        let cal = CalendarModel(calendar: sundayFirst, today: today)
        let dec = cal.info(offset: 0)
        check("center month", "\(dec.year)-\(dec.month)", "2026-12")
        check("Dec 2026 starts Tuesday (2 blanks)", "\(dec.leadingBlanks)", "2")
        check("Dec 2026 days", "\(dec.dayCount)", "31")
        check("Dec 13 2026 is Sunday", "\(dec.weekday(of: 13))", "1")
        check("Dec 19 2026 is Saturday", "\(dec.weekday(of: 19))", "7")
        check("previous month", "\(cal.info(offset: -1).month)", "11")
        let jan = cal.info(offset: 1)
        check("next month", "\(jan.year)-\(jan.month)", "2027-1")
        check("Jan 2027 starts Friday (5 blanks)", "\(jan.leadingBlanks)", "5")
        check("Feb 2028 leap days", "\(cal.info(year: 2028, month: 2).dayCount)", "29")
        check("Feb 1900 days", "\(cal.info(year: 1900, month: 2).dayCount)", "28")
        check("Feb 2000 days", "\(cal.info(year: 2000, month: 2).dayCount)", "29")
        check("weekday letters", cal.weekdayHeadings.map(\.letter).joined(), "SMTWTFS")
        cal.shift(by: 1)
        check("scroll right → Jan 2027", "\(cal.year)-\(cal.month)", "2027-1")
        cal.shift(by: -2)
        check("scroll left twice → Nov 2026", "\(cal.year)-\(cal.month)", "2026-11")
        cal.setYear(1969)
        check("pick year 1969", "\(cal.year)-\(cal.month)", "1969-11")
        cal.goToToday(today)
        check("Today", "\(cal.year)-\(cal.month)", "2026-12")
        check("is today", "\(cal.isToday(year: 2026, month: 12, day: 13, now: today))", "true")
        var mondayFirst = sundayFirst
        mondayFirst.firstWeekday = 2
        let calMon = CalendarModel(calendar: mondayFirst, today: today)
        check("Monday-first letters", calMon.weekdayHeadings.map(\.letter).joined(), "MTWTFSS")
        check("Monday-first Dec 2026 blanks", "\(calMon.info(offset: 0).leadingBlanks)", "1")

        print(failures == 0 ? "\nAll tests passed." : "\n\(failures) test(s) failed.")
        exit(failures == 0 ? 0 : 1)
    }
}
