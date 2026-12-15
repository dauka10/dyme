import SwiftUI
import DymeCore

/// Month grid of daily scores (the "evaluation calendar"). Embedded in the Main tab.
struct MonthCalendar: View {
    @EnvironmentObject var model: AppModel
    @State private var month = Calendar.current.startOfMonth(for: Date())
    @State private var selected: DayEvaluation?

    private let cal = Calendar.current
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Button { shift(-1) } label: { Image(systemName: "chevron.left") }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Previous month")
                Spacer()
                Text(month.formatted(.dateTime.month(.wide).year())).font(.headline)
                Spacer()
                Button { shift(1) } label: { Image(systemName: "chevron.right") }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Next month")
            }

            LazyVGrid(columns: columns, spacing: 6) {
                // Index-keyed: the symbols repeat ("S", "T"), and value-keyed ForEach drops duplicates.
                // Rotated so the header matches cal.firstWeekday (e.g. Monday-first locales).
                ForEach(0..<7, id: \.self) { i in
                    Text(cal.veryShortWeekdaySymbols[(i + cal.firstWeekday - 1) % 7])
                        .font(.caption).foregroundStyle(.secondary)
                }
                ForEach(0..<leadingBlanks, id: \.self) { _ in Color.clear.frame(height: 40) }
                ForEach(daysInMonth, id: \.self) { date in
                    let e = model.history.days[DayKey(date)]
                    DayCell(date: date, evaluation: e)
                        .onTapGesture { selected = e }
                }
            }

            if let avg = model.history.average(lastDays: 7) {
                Text("7-day average: \((avg / 10).formatted(.number.precision(.fractionLength(1))))/10")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
        .sheet(item: $selected) { DayDetail(evaluation: $0) }
    }

    private var daysInMonth: [Date] {
        guard let range = cal.range(of: .day, in: .month, for: month) else { return [] }
        return range.compactMap { cal.date(byAdding: .day, value: $0 - 1, to: month) }
    }

    private var leadingBlanks: Int {
        (cal.component(.weekday, from: month) - cal.firstWeekday + 7) % 7
    }

    private func shift(_ n: Int) {
        month = cal.date(byAdding: .month, value: n, to: month) ?? month
    }
}

struct DayCell: View {
    let date: Date
    let evaluation: DayEvaluation?

    var body: some View {
        let score = evaluation?.score ?? 0
        Text("\(Calendar.current.component(.day, from: date))")
            .font(.callout.monospacedDigit())
            .frame(maxWidth: .infinity, minHeight: 40)
            .background(RoundedRectangle(cornerRadius: 8)
                .fill(evaluation == nil ? Color.secondary.opacity(0.08) : Color.accentColor.opacity(0.15 + 0.85 * score / 100)))
            .foregroundStyle(score > 60 ? .white : .primary)
            .accessibilityLabel(date.formatted(date: .complete, time: .omitted))
            .accessibilityValue(evaluation.map { "Score \(($0.score / 10).formatted(.number.precision(.fractionLength(1)))) out of 10" } ?? "No data")
    }
}

struct DayDetail: View {
    let evaluation: DayEvaluation
    var body: some View {
        NavigationStack {
            List {
                LabeledContent("Score", value: "\((evaluation.score / 10).formatted(.number.precision(.fractionLength(1))))/10 · \(evaluation.grade.rawValue)")
                LabeledContent("Focus", value: "\(Int(evaluation.totals.focusMinutes)) min")
                LabeledContent("Reading (credited)", value: "\(Int(evaluation.totals.creditedReadingMinutes)) min")
                LabeledContent("Aligned apps", value: "\(Int(evaluation.totals.alignedMinutes)) min")
                LabeledContent("Detours", value: "\(Int(evaluation.totals.detourMinutes)) min")
                Section("Insights") { ForEach(evaluation.insights, id: \.self) { Text($0) } }
            }
            .navigationTitle(evaluation.day.rawValue)
        }
    }
}

extension DayEvaluation: @retroactive Identifiable {
    public var id: String { day.rawValue }
}

extension Calendar {
    func startOfMonth(for date: Date) -> Date {
        self.date(from: dateComponents([.year, .month], from: date)) ?? date
    }
}
