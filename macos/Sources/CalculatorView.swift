import SwiftUI
import AppKit

struct CalculatorView: View {
    @ObservedObject var model: CalculatorModel
    @ObservedObject var loginItem: LoginItem
    var onHide: () -> Void
    var onQuit: () -> Void

    @State private var copied = false

    var body: some View {
        VStack(spacing: 10) {
            header
            display
            keypad
        }
        .padding(12)
        .frame(width: 272)
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 6) {
            Text("MenuCalc")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.secondary)
            Spacer()
            Button {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(model.copyText, forType: .string)
                copied = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { copied = false }
            } label: {
                Image(systemName: copied ? "checkmark" : "doc.on.doc")
            }
            .buttonStyle(.borderless)
            .help("Copy result (⌘C)")

            Menu {
                Toggle("Open at Login", isOn: Binding(get: { loginItem.isEnabled }, set: { loginItem.set($0) }))
                Divider()
                Button("Hide  (Esc)", action: onHide)
                Button("Quit MenuCalc", action: onQuit)
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Options")

            Button(action: onQuit) {
                Image(systemName: "power")
            }
            .buttonStyle(.borderless)
            .help("Quit MenuCalc (⌘Q)")
        }
        .foregroundStyle(.secondary)
    }

    // MARK: Display

    private var display: some View {
        VStack(alignment: .trailing, spacing: 2) {
            Text(model.secondaryText)
                .font(.system(size: 13, design: .rounded))
                .foregroundStyle(model.errorMessage == nil ? Color.secondary : Color.red)
                .lineLimit(1)
                .truncationMode(.head)
            HStack(alignment: .lastTextBaseline) {
                Button(action: model.backspace) {
                    Image(systemName: "delete.left")
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .help("Backspace (Delete key)")
                Spacer(minLength: 8)
                Text(model.mainText)
                    .font(.system(size: 40, weight: .light, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.35)
                    .truncationMode(.head)
                    .textSelection(.enabled)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .trailing)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(0.06)))
    }

    // MARK: Keypad

    private var keypad: some View {
        Grid(horizontalSpacing: 6, verticalSpacing: 6) {
            GridRow {
                Key("AC", .utility) { model.clear() }
                Key("±", .utility) { model.toggleSign() }
                Key("%", .utility) { model.percent() }
                Key("÷", .operation) { model.operation("÷") }
            }
            GridRow {
                Key("7") { model.digit("7") }
                Key("8") { model.digit("8") }
                Key("9") { model.digit("9") }
                Key("×", .operation) { model.operation("×") }
            }
            GridRow {
                Key("4") { model.digit("4") }
                Key("5") { model.digit("5") }
                Key("6") { model.digit("6") }
                Key("−", .operation) { model.operation("−") }
            }
            GridRow {
                Key("1") { model.digit("1") }
                Key("2") { model.digit("2") }
                Key("3") { model.digit("3") }
                Key("+", .operation) { model.operation("+") }
            }
            GridRow {
                Key("0") { model.digit("0") }
                    .gridCellColumns(2)
                Key(".") { model.decimalPoint() }
                Key("=", .operation) { model.equals() }
            }
        }
    }
}

private struct Key: View {
    enum Kind { case digit, operation, utility }

    let title: String
    let kind: Kind
    let action: () -> Void

    init(_ title: String, _ kind: Kind = .digit, action: @escaping () -> Void) {
        self.title = title
        self.kind = kind
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 21, weight: .medium, design: .rounded))
                .frame(maxWidth: .infinity)
                .frame(height: 46)
                .contentShape(Rectangle())
        }
        .buttonStyle(KeyStyle(kind: kind))
        .focusable(false)
    }
}

private struct KeyStyle: ButtonStyle {
    let kind: Key.Kind

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(kind == .operation ? Color.white : Color.primary)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(background)
                    .opacity(configuration.isPressed ? 0.55 : 1)
            )
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
    }

    private var background: Color {
        switch kind {
        case .digit: return Color.primary.opacity(0.10)
        case .operation: return Color.orange
        case .utility: return Color.primary.opacity(0.20)
        }
    }
}
