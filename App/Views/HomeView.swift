import SwiftUI
import DymeCore

struct HomeView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var behavior: BehaviorModel
    @State private var editingGoal = false
    // `-openReview YES` launch argument (debug/screenshots) opens the day review.
    @State private var showingReview = UserDefaults.standard.bool(forKey: "openReview")
    // `-openRating YES` opens "Why this rating?" (debug/screenshots).
    @State private var showingRating = UserDefaults.standard.bool(forKey: "openRating")

    var body: some View {
        List {
            if DemoBuild.isOn {
                Section {
                    Label("Demo with sample days. Start a focus session to see it in the Dynamic Island.",
                          systemImage: "sparkles")
                        .font(.footnote)
                }
            }

            Section("Goal") {
                if let goal = model.goal {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(goal.title).font(.title3.bold())
                        Text("Target \(Int(goal.dailyTargetMinutes)) min/day")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                }
                Button(model.goal == nil ? "Set your goal" : "Edit goal") { editingGoal = true }
            }

            BehaviorSection()

            if DemoFlag.isOn { DetourDemoSection() }

            Section("Today") {
                if let e = model.today {
                    ScoreRing(score: e.score, grade: e.grade)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                    ComponentRow(label: "Focus", value: e.components.focus)
                    ComponentRow(label: "Reading", value: e.components.reading)
                    ComponentRow(label: "Aligned apps", value: e.components.alignment)
                    if let r = e.components.resistance { ComponentRow(label: "Shield resistance", value: r) }
                    ForEach(e.insights, id: \.self) { Text($0).font(.callout) }
                    NavigationLink { ReviewView() } label: {
                        Label("Day review", systemImage: "magnifyingglass")
                    }
                } else {
                    Text("Set a goal to start scoring your day.").foregroundStyle(.secondary)
                }
                LabeledContent("Streak", value: "\(model.history.currentStreak()) days")
            }

            Section("Focus session") {
                if let s = model.activeSession {
                    Text("Running since \(s.start.formatted(date: .omitted, time: .shortened))")
                    Button(role: .destructive) { model.endFocus() } label: {
                        Label("End focus", systemImage: "stop.circle")
                    }
                } else {
                    Button { model.startFocus() } label: {
                        Label("Start focus · 25 min", systemImage: "play.circle.fill")
                    }
                }
                if !DemoBuild.isOn {
                    Button {
                        model.scanSticker()
                    } label: {
                        Label(model.activeSession == nil ? "Scan sticker to focus" : "Scan sticker to release",
                              systemImage: "wave.3.right")
                    }
                    .disabled(!NFCService.isAvailable)
                }
                #if DEBUG
                Button("Debug: toggle without sticker") {
                    try? model.controller.toggle(tagID: nil, plannedMinutes: 1)
                    model.refresh()
                }
                #endif
            }

            Section("Calendar") {
                MonthCalendar()
            }

            Section {
                NavigationLink { ReaderLibraryView() } label: {
                    Label("Reading list", systemImage: "doc.text.magnifyingglass")
                }
            } footer: {
                Text("Papers you read here count toward your score.")
            }
        }
        .navigationTitle("Dyme")
        .task { await behavior.refresh(screenTimeAvailable: model.authorized || DemoFlag.isOn) }
        .refreshable { model.refresh() }
        // A session, a shield or a usage threshold changed today's signals: re-rate the day too.
        .onChange(of: model.today) { _, _ in Task { await behavior.refresh(screenTimeAvailable: model.authorized || DemoFlag.isOn) } }
        .sheet(isPresented: $editingGoal) { GoalEditor() }
        .navigationDestination(isPresented: $showingReview) { ReviewView() }
        .navigationDestination(isPresented: $showingRating) { BehaviorDetailView() }
    }
}

struct ScoreRing: View {
    let score: Double
    let grade: DayEvaluation.Grade

    var body: some View {
        ZStack {
            Circle().stroke(.quaternary, lineWidth: 14)
            Circle()
                .trim(from: 0, to: score / 100)
                .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack {
                Text((score / 10).formatted(.number.precision(.fractionLength(1))))
                    .font(.system(size: 44, weight: .bold, design: .rounded))
                Text("out of 10").font(.caption).foregroundStyle(.secondary)
                Text(grade.rawValue.capitalized).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .frame(width: 160, height: 160)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Today's score \((score / 10).formatted(.number.precision(.fractionLength(1)))) out of 10, \(grade.rawValue)")
    }
}

struct ComponentRow: View {
    let label: String
    let value: Double
    var body: some View {
        LabeledContent(label) {
            ProgressView(value: value).frame(width: 120)
        }
        .accessibilityValue("\(Int(value * 100)) percent")
    }
}

struct GoalEditor: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) var dismiss
    @State private var title = ""
    @State private var keywords = ""
    @State private var minutes = 120.0

    var body: some View {
        NavigationStack {
            Form {
                TextField("Goal (e.g. Finish my thesis)", text: $title)
                TextField("Keywords, comma-separated", text: $keywords)
                Stepper("Daily target: \(Int(minutes)) min", value: $minutes, in: 15...600, step: 15)
            }
            .navigationTitle("Goal")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        model.setGoal(title: title, keywords: keywords, minutes: minutes)
                        dismiss()
                    }.disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .onAppear {
                if let g = model.goal {
                    title = g.title; keywords = g.keywords.joined(separator: ", "); minutes = g.dailyTargetMinutes
                }
            }
        }
    }
}
