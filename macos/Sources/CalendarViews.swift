import SwiftUI

/// Previous, current and next month side by side. ‹ › (or trackpad / mouse-wheel scroll, or a drag)
/// moves a month at a time; click the year to jump to any year.
struct CalendarStrip: View {
    @ObservedObject var model: CalendarModel
    @State private var showYearPicker = false

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                arrow("chevron.left", help: "Previous month (or scroll left)") { model.shift(by: -1) }
                Spacer()
                Button {
                    showYearPicker = true
                } label: {
                    HStack(spacing: 3) {
                        Text(String(model.year))
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8, weight: .bold))
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(RoundedRectangle(cornerRadius: 5).fill(Color.primary.opacity(0.07)))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Click to choose another year")
                .popover(isPresented: $showYearPicker, arrowEdge: .bottom) {
                    YearPicker(model: model, isPresented: $showYearPicker)
                }
                Button("Today") { model.goToToday() }
                    .buttonStyle(.borderless)
                    .font(.system(size: 11))
                    .help("Back to the current month")
                Spacer()
                arrow("chevron.right", help: "Next month (or scroll right)") { model.shift(by: 1) }
            }

            HStack(alignment: .top, spacing: 12) {
                ForEach(-1...1, id: \.self) { offset in
                    MonthGrid(model: model, info: model.info(offset: offset), isCenter: offset == 0)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, 10)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 25).onEnded { drag in
                if drag.translation.width < -25 { model.shift(by: 1) }
                else if drag.translation.width > 25 { model.shift(by: -1) }
            }
        )
        .background(
            GeometryReader { geo in
                Color.clear.preference(key: CalendarFrameKey.self, value: geo.frame(in: .global))
            }
        )
    }

    private func arrow(_ symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .frame(width: 24, height: 20)
                .background(RoundedRectangle(cornerRadius: 5).fill(Color.primary.opacity(0.07)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

struct CalendarFrameKey: PreferenceKey {
    static let defaultValue: CGRect = .zero
    static func reduce(value: inout CGRect, nextValue: () -> CGRect) { value = nextValue() }
}

/// Saturday blue, Sunday red, weekdays normal.
func weekdayColor(_ weekday: Int) -> Color {
    switch weekday {
    case 1: return .red
    case 7: return .blue
    default: return .primary
    }
}

struct MonthGrid: View {
    @ObservedObject var model: CalendarModel
    let info: CalendarModel.MonthInfo
    let isCenter: Bool

    private let cellHeight: CGFloat = 16

    var body: some View {
        let headings = model.weekdayHeadings
        VStack(spacing: 3) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(isCenter ? Color.accentColor : Color.primary)
                .lineLimit(1)
            Grid(horizontalSpacing: 0, verticalSpacing: 1) {
                GridRow {
                    ForEach(0..<7, id: \.self) { i in
                        Text(headings[i].letter)
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(weekdayColor(headings[i].weekday).opacity(0.85))
                            .frame(maxWidth: .infinity)
                    }
                }
                ForEach(0..<6, id: \.self) { row in
                    GridRow {
                        ForEach(0..<7, id: \.self) { col in
                            dayCell(row * 7 + col - info.leadingBlanks + 1)
                        }
                    }
                }
            }
        }
        .frame(minWidth: 112, maxWidth: .infinity)
    }

    private var title: String {
        let name = model.monthName(info.month)
        return info.year == model.year ? name : "\(name) \(String(info.year))"
    }

    @ViewBuilder
    private func dayCell(_ day: Int) -> some View {
        if day >= 1 && day <= info.dayCount {
            let today = model.isToday(year: info.year, month: info.month, day: day)
            Text("\(day)")
                .font(.system(size: 10, weight: today ? .bold : .regular).monospacedDigit())
                .foregroundStyle(today ? Color.white : weekdayColor(info.weekday(of: day)))
                .frame(maxWidth: .infinity)
                .frame(height: cellHeight)
                .background {
                    if today { Circle().fill(Color.accentColor).frame(width: cellHeight + 1, height: cellHeight + 1) }
                }
        } else {
            Color.clear.frame(height: cellHeight)
        }
    }
}

/// Pick any year: a page of 12 years with arrows, or type one in.
struct YearPicker: View {
    @ObservedObject var model: CalendarModel
    @Binding var isPresented: Bool
    @State private var start = 2021
    @State private var typed = ""

    private var thisYear: Int { model.calendar.component(.year, from: Date()) }

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Button { start = max(1, start - 12) } label: { Image(systemName: "chevron.left") }
                    .buttonStyle(.borderless)
                Spacer()
                Text("\(String(start)) – \(String(start + 11))")
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                Button { start = min(9988, start + 12) } label: { Image(systemName: "chevron.right") }
                    .buttonStyle(.borderless)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(56), spacing: 6), count: 4), spacing: 6) {
                ForEach(start..<(start + 12), id: \.self) { y in
                    Button {
                        model.setYear(y)
                        isPresented = false
                    } label: {
                        Text(String(y))
                            .font(.system(size: 12, weight: y == thisYear ? .bold : .regular))
                            .frame(width: 56, height: 26)
                            .background(RoundedRectangle(cornerRadius: 6)
                                .fill(y == model.year ? Color.accentColor : Color.primary.opacity(0.07)))
                            .foregroundStyle(y == model.year ? Color.white : Color.primary)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            HStack(spacing: 6) {
                TextField("Type a year", text: $typed)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 100)
                    .onSubmit(applyTyped)
                Button("Go", action: applyTyped)
                Spacer()
                Button("This Year") {
                    model.setYear(thisYear)
                    isPresented = false
                }
            }
        }
        .padding(12)
        .frame(width: 262)
        .onAppear {
            start = max(1, min(9988, model.year - 5))
            typed = ""
        }
    }

    private func applyTyped() {
        guard let y = Int(typed.trimmingCharacters(in: .whitespaces)), (1...9999).contains(y) else { return }
        model.setYear(y)
        isPresented = false
    }
}
