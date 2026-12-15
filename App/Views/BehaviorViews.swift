import SwiftUI
import Charts
import DymeCore

/// Rating card on the Main tab: the running rating, today's change, and the top reasons.
struct BehaviorSection: View {
    @EnvironmentObject var behavior: BehaviorModel

    var body: some View {
        Section {
            if behavior.goals.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Rate your whole day").font(.headline)
                    Text("Set daily goals for moving, focus, sleep and detours. Dyme checks them against Screen Time and Apple Health, and your rating moves up or down.")
                        .font(.callout).foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
                NavigationLink { BehaviorGoalsView() } label: { Label("Set daily goals", systemImage: "flag.checkered") }
            } else {
                RatingHeader(rating: behavior.rating.value, verdict: behavior.today)
                ForEach(Array(highlights.enumerated()), id: \.offset) { _, f in FindingRow(finding: f) }
                Picker("Today is", selection: Binding(get: { behavior.kind }, set: { k in Task { await behavior.setKind(k) } })) {
                    ForEach([DayContext.Kind.normal, .restDay, .sick, .travel], id: \.self) { Text($0.title).tag($0) }
                }
                NavigationLink { BehaviorDetailView() } label: { Label("Why this rating?", systemImage: "list.bullet.rectangle") }
            }
        } header: {
            Text("Rating")
        } footer: {
            if !behavior.goals.isEmpty, !behavior.healthRequested {
                Text("Connect Apple Health in Settings so move and sleep goals can be judged.")
            }
        }
    }

    /// The biggest reasons first, plus one note (missing data, pending, day type) if there is one.
    private var highlights: [BehaviorFinding] {
        guard let v = behavior.today else { return [] }
        let scored = v.findings.filter { $0.points != 0 }.sorted { abs($0.points) > abs($1.points) }.prefix(3)
        let note = v.findings.first { [.insufficientData, .pending, .contextExempt, .dataAnomaly].contains($0.kind) }
        return Array(scored) + (note.map { [$0] } ?? [])
    }
}

struct RatingHeader: View {
    let rating: Double
    let verdict: BehaviorVerdict?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(Int(rating.rounded()), format: .number)
                    .font(.system(size: 44, weight: .bold, design: .rounded))
                Text("rating").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if let v = verdict {
                VStack(alignment: .trailing, spacing: 2) {
                    Text(v.delta, format: .number.precision(.fractionLength(1)).sign(strategy: .always()))
                        .font(.title2.bold().monospacedDigit())
                        .foregroundStyle(v.delta.tint)
                    Text("today · \(v.band.title)").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Rating \(Int(rating.rounded())). " + (verdict.map { "Today \($0.delta.formatted(.number.precision(.fractionLength(1)).sign(strategy: .always()))), \($0.band.title)." } ?? ""))
    }
}

struct FindingRow: View {
    let finding: BehaviorFinding

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: finding.points > 0 ? "arrow.up.circle.fill" : finding.points < 0 ? "arrow.down.circle.fill" : "info.circle")
                .foregroundStyle(finding.points.tint)
            Text(finding.message).font(.callout)
            Spacer(minLength: 8)
            if finding.points != 0 {
                Text(finding.points, format: .number.precision(.fractionLength(1)).sign(strategy: .always()))
                    .font(.callout.monospacedDigit()).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Full breakdown: rating history, every reason with its points, and how the engine works.
struct BehaviorDetailView: View {
    @EnvironmentObject var behavior: BehaviorModel

    var body: some View {
        List {
            if behavior.history.count > 1 {
                Section("Rating over time") {
                    Chart(behavior.history, id: \.date) { p in
                        LineMark(x: .value("Day", p.date, unit: .day), y: .value("Rating", p.rating))
                            .interpolationMethod(.monotone)
                        PointMark(x: .value("Day", p.date, unit: .day), y: .value("Rating", p.rating)).symbolSize(20)
                    }
                    .chartYScale(domain: .automatic(includesZero: false))
                    .frame(height: 160)
                    .accessibilityLabel("Rating history, now \(Int(behavior.rating.value.rounded()))")
                }
            }
            if let v = behavior.today {
                group("Helped", v.findings.filter { $0.points > 0 })
                group("Cost points", v.findings.filter { $0.points < 0 })
                group("Notes", v.findings.filter { $0.points == 0 })
            } else {
                Text("No rating yet today.").foregroundStyle(.secondary)
            }
            Section {
                NavigationLink { BehaviorGoalsView() } label: { Label("Daily goals", systemImage: "flag.checkered") }
            } footer: {
                Text("Your rating changes only when what you did conflicts with a goal you set, like scrolling while a goal waited. Missing data, sick days and rest days never cost points. Everything is computed on this iPhone.")
            }
        }
        .navigationTitle("Why this rating?")
        .refreshable { await behavior.refresh() }
    }

    @ViewBuilder
    private func group(_ title: String, _ findings: [BehaviorFinding]) -> some View {
        if !findings.isEmpty {
            Section(title) { ForEach(Array(findings.enumerated()), id: \.offset) { _, f in FindingRow(finding: f) } }
        }
    }
}

/// Daily goals the BehaviorEngine judges the day against.
struct BehaviorGoalsView: View {
    @EnvironmentObject var behavior: BehaviorModel
    @Environment(\.dismiss) private var dismiss

    @State private var moveOn = false
    @State private var kcal = 500.0
    @State private var stepsOn = false
    @State private var steps = 8000.0
    @State private var exerciseOn = false
    @State private var exercise = 30.0
    @State private var focusOn = false
    @State private var focus = 120.0
    @State private var limitOn = false
    @State private var limit = 60.0
    @State private var sleepOn = false
    @State private var bedtime = 23.0
    @State private var sleepHours = 8.0

    var body: some View {
        Form {
            Section {
                Toggle("Active calories", isOn: $moveOn)
                if moveOn { Stepper("\(Int(kcal)) kcal", value: $kcal, in: 100...1500, step: 50) }
                Toggle("Steps", isOn: $stepsOn)
                if stepsOn { Stepper("\(Int(steps)) steps", value: $steps, in: 2000...30000, step: 1000) }
                Toggle("Exercise", isOn: $exerciseOn)
                if exerciseOn { Stepper("\(Int(exercise)) min", value: $exercise, in: 10...180, step: 5) }
            } header: { Text("Move") } footer: { Text("Measured by Apple Health. Wear your watch for the best results.") }

            Section {
                Toggle("Focus time", isOn: $focusOn)
                if focusOn { Stepper("\(Int(focus)) min", value: $focus, in: 15...480, step: 15) }
            } header: { Text("Focus") } footer: { Text("Focus sessions, time in your goal apps and reading in Dyme.") }

            Section {
                Toggle("Limit detour apps", isOn: $limitOn)
                if limitOn { Stepper("Under \(Int(limit)) min", value: $limit, in: 0...240, step: 15) }
            } header: { Text("Detours") } footer: { Text("The apps you picked as detours in Settings.") }

            Section {
                Toggle("Sleep", isOn: $sleepOn)
                if sleepOn {
                    Stepper("In bed by \(BehaviorGoal.clock(bedtime))", value: $bedtime, in: 20...26, step: 0.5)
                    Stepper("\(sleepHours.formatted()) h of sleep", value: $sleepHours, in: 5...10, step: 0.5)
                }
            } header: { Text("Sleep") }
        }
        .navigationTitle("Daily goals")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { Task { await behavior.saveGoals(goals); dismiss() } }
            }
        }
        .onAppear(perform: load)
    }

    private var goals: [BehaviorGoal] {
        var g: [BehaviorGoal] = []
        if moveOn { g.append(.activeCalories(kcal)) }
        if stepsOn { g.append(.steps(steps)) }
        if exerciseOn { g.append(.exerciseMinutes(exercise)) }
        if focusOn { g.append(.focusMinutes(focus)) }
        if limitOn { g.append(.limit(.userDetour, limit)) }
        if sleepOn { g.append(.sleep(bedtimeHour: bedtime, hours: sleepHours)) }
        return g
    }

    private func load() {
        for g in behavior.goals {
            switch g {
            case .activeCalories(let v): moveOn = true; kcal = v
            case .steps(let v): stepsOn = true; steps = v
            case .exerciseMinutes(let v): exerciseOn = true; exercise = v
            case .focusMinutes(let v): focusOn = true; focus = v
            case .limit(_, let v): limitOn = true; limit = v
            case .sleep(let b, let h): sleepOn = true; bedtime = b; sleepHours = h
            case .categoryMinutes: break
            }
        }
    }
}

extension BehaviorVerdict.Band {
    var title: String {
        switch self {
        case .strongPenalty: "rough day"
        case .penalty: "drifted"
        case .neutral: "even"
        case .reward: "good day"
        case .strongReward: "great day"
        }
    }
}

private extension Double {
    var tint: Color { self > 0 ? .green : self < 0 ? .orange : .secondary }
}
