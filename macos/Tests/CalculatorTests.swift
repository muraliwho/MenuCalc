import Foundation

/// Command-line checks for the calculator logic (run by test.sh and CI).
@main
struct CalculatorTests {
    static var failures = 0

    static func check(_ name: String, _ actual: String, _ expected: String) {
        if actual == expected {
            print("✓ \(name) = \(actual)")
        } else {
            print("✗ \(name): got \(actual), expected \(expected)")
            failures += 1
        }
    }

    static func eval(_ e: String) -> String {
        (try? CalculatorModel.evaluate(e)).map(NumberText.display) ?? "error"
    }

    static func press(_ keys: String) -> CalculatorModel {
        let m = CalculatorModel()
        for k in keys {
            switch k {
            case "0"..."9": m.digit(k)
            case ".": m.decimalPoint()
            case "+", "−", "×", "÷": m.operation(k)
            case "%": m.percent()
            case "=": m.equals()
            case "±": m.toggleSign()
            case "C": m.clear()
            case "<": m.backspace()
            default: fatalError("unknown key \(k)")
            }
        }
        return m
    }

    static func main() {
        // Evaluation
        check("2+3×4", eval("2+3×4"), "14")
        check("10−4−3", eval("10−4−3"), "3")
        check("100÷8", eval("100÷8"), "12.5")
        check("200+10%", eval("200+10%"), "220")
        check("200−10%", eval("200−10%"), "180")
        check("50×10%", eval("50×10%"), "5")
        check("10%", eval("10%"), "0.1")
        check("6×−2", eval("6×−2"), "−12")
        check("0.1+0.2", eval("0.1+0.2"), "0.3")
        check("1234567×1000", eval("1234567×1000"), "1,234,567,000")
        check("1÷0", eval("1÷0"), "error")
        check("1E−5×2", eval("1E−5×2"), "2E−5")

        // Key presses
        check("keys 12+7=", press("12+7=").mainText, "19")
        check("keys 12+7= then ×2=", press("12+7=×2=").mainText, "38")
        check("keys 5= then 3", press("5=3").mainText, "3")
        check("keys 007", press("007").mainText, "7")
        check("keys 1..5", press("1..5").mainText, "1.5")
        check("keys 9+×3", press("9+×3").mainText, "9×3")
        check("keys 5±", press("5±").mainText, "−5")
        check("keys 5±±", press("5±±").mainText, "5")
        check("keys 8−3±=", press("8−3±=").mainText, "11")
        check("keys 123<", press("123<").mainText, "12")
        check("keys preview", press("2+3×4").secondaryText, "= 14")
        check("keys after =", press("2+3=").secondaryText, "2+3 =")
        check("keys AC", press("2+3=C").mainText, "0")
        check("keys ÷0=", press("4÷0=").secondaryText, "Cannot divide by zero")

        print(failures == 0 ? "\nAll tests passed." : "\n\(failures) test(s) failed.")
        exit(failures == 0 ? 0 : 1)
    }
}
