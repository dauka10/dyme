import SwiftUI
import DymeCore

struct HomeView: View {
    @EnvironmentObject var model: AppModel
    @State private var editingGoal = false

    var body: some View {
        List {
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
                } else {
                    Text("Set a goal to start scoring your day.").foregroundStyle(.secondary)
                }
                LabeledContent("Streak", value: "\(model.history.currentStreak()) days")
            }

            Section("Focus session") {
                if let s = model.activeSession {
                    Text("Running since \(s.start.formatted(date: .omitted, time: .shortened))")
                    Text("Tap your sticker again to end it.").font(.footnote).foregroundStyle(.secondary)
                }
                Button {
                    model.scanSticker()
                } label: {
                    Label(model.activeSession == nil ? "Scan sticker to focus" : "Scan sticker to release",
                          systemImage: "wave.3.right")
                }
                .disabled(!NFCService.isAvailable)
                #if DEBUG
                Button("Debug: toggle without sticker") {
                    try? model.controller.toggle(tagID: nil, plannedMinutes: 1)
                    model.refresh()
                }
                #endif
            }
        }
        .navigationTitle("Dyme")
        .sheet(isPresented: $editingGoal) { GoalEditor() }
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
                Text("\(Int(score))").font(.system(size: 44, weight: .bold, design: .rounded))
                Text(grade.rawValue.capitalized).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .frame(width: 160, height: 160)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Today's score \(Int(score)) out of 100, \(grade.rawValue)")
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
