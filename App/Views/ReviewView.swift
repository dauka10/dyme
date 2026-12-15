import SwiftUI
import Charts
import DymeCore

/// The "game review" of today. Free users see the score and a teaser; Pro users see the analysis.
struct ReviewView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var store: Store
    @State private var review: DayReview?
    @State private var showingPaywall = false

    var body: some View {
        List {
            if let review {
                Section {
                    VStack(spacing: 4) {
                        Text(review.score, format: .number.precision(.fractionLength(1)))
                            .font(.system(size: 56, weight: .bold, design: .rounded))
                        + Text(" / 10").font(.title2).foregroundStyle(.secondary)
                        Text(summary(review)).font(.subheadline).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .combine)
                }

                if store.isPro {
                    analysis(review)
                } else {
                    teaser(review)
                }
            } else {
                Text("Set a goal to get your first review.").foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Day review")
        .onAppear { review = model.todayReview() }
        .onChange(of: model.today) { _, _ in review = model.todayReview() }
        .sheet(isPresented: $showingPaywall) { PaywallView() }
    }

    private func summary(_ r: DayReview) -> String {
        switch r.blunders.count {
        case 0: return "No blunders today."
        case 1: return "1 moment cost you points."
        default: return "\(r.blunders.count) moments cost you points."
        }
    }

    // MARK: Free

    @ViewBuilder
    private func teaser(_ r: DayReview) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                Text("See where your day turned").font(.headline)
                Text("Pro shows each blunder (when you drifted, for how long, what it cost), the best move you missed, your score hour by hour, and weekly trends.")
                    .font(.callout).foregroundStyle(.secondary)
                Button { showingPaywall = true } label: {
                    Text(store.annual.flatMap(store.trialText(for:)).map { "Start \($0)" } ?? "Unlock the full review")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .padding(.top, 4)
            }
            .padding(.vertical, 4)
        }
    }

    // MARK: Pro

    @ViewBuilder
    private func analysis(_ r: DayReview) -> some View {
        if let best = r.bestMove {
            Section("Best move") {
                VStack(alignment: .leading, spacing: 4) {
                    Text(best.description).font(.headline)
                    if let t = best.time {
                        Text("at \(t.formatted(date: .omitted, time: .shortened))").foregroundStyle(.secondary)
                    }
                    Text("\(fmt(best.scoreBefore)) → \(fmt(best.scoreAfter))  (+\(fmt(best.gain)))")
                        .font(.callout.monospacedDigit()).foregroundStyle(.green)
                }
                .accessibilityElement(children: .combine)
            }
        }

        if r.timeline.count > 1 {
            Section("Score through the day") {
                Chart(r.timeline, id: \.time) { p in
                    LineMark(x: .value("Time", p.time), y: .value("Score", p.score))
                        .interpolationMethod(.monotone)
                    AreaMark(x: .value("Time", p.time), y: .value("Score", p.score))
                        .foregroundStyle(Color.accentColor.opacity(0.15))
                        .interpolationMethod(.monotone)
                }
                .chartYScale(domain: 0...10)
                .frame(height: 160)
                .accessibilityLabel("Score rose to \(fmt(r.score)) by \(r.timeline.last!.time.formatted(date: .omitted, time: .shortened))")
            }
        }

        Section("Blunders") {
            if r.blunders.isEmpty {
                Text("Clean game. Nothing to fix today.").foregroundStyle(.secondary)
            }
            ForEach(r.blunders) { b in
                HStack(alignment: .firstTextBaseline) {
                    Text(b.severity.rawValue).font(.headline.monospaced()).foregroundStyle(color(b.severity)).frame(width: 30, alignment: .leading)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title(b.kind))
                        Text("\(b.time.formatted(date: .omitted, time: .shortened)) · Better: \(b.alternative.lowercasedFirst)")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text("−\(fmt(b.cost))").font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
        }

        Section("This week") {
            Chart(lastSevenDays(), id: \.date) { d in
                BarMark(x: .value("Day", d.date, unit: .day), y: .value("Score", d.score))
            }
            .chartYScale(domain: 0...10)
            .frame(height: 140)
            if let avg = model.history.average(lastDays: 7) {
                LabeledContent("7-day average", value: fmt(avg / 10))
            }
        }
    }

    private func lastSevenDays() -> [(date: Date, score: Double)] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        return (0..<7).reversed().compactMap { offset in
            guard let d = cal.date(byAdding: .day, value: -offset, to: today) else { return nil }
            return (d, (model.history.days[DayKey(d)]?.score ?? 0) / 10)
        }
    }

    private func title(_ kind: DayReview.Blunder.Kind) -> String {
        switch kind {
        case .detour(let m): return "\(Int(m)) min in detour apps"
        case .brokenSession(let m, let planned): return "Session ended after \(Int(m)) of \(Int(planned)) min"
        case .shieldOverride: return "Asked to get past the shield"
        }
    }

    private func color(_ s: DayReview.Blunder.Severity) -> Color {
        switch s {
        case .blunder: return .red
        case .mistake: return .orange
        case .inaccuracy: return .yellow
        }
    }

    private func fmt(_ x: Double) -> String { x.formatted(.number.precision(.fractionLength(1))) }
}

private extension String {
    var lowercasedFirst: String { prefix(1).lowercased() + dropFirst() }
}
