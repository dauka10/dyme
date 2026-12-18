import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit
import DymeCore

@main
struct DymeWidgets: WidgetBundle {
    var body: some Widget {
        FocusLiveActivity()
        DetourLiveActivity()
    }
}

/// A running focus session in the Dynamic Island and on the Lock Screen.
/// The countdown and the ring tick on their own (timer views), so the app only updates on real changes.
struct FocusLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: FocusActivityAttributes.self) { context in
            FocusLockScreenView(goal: context.attributes.goalTitle, state: context.state)
                .padding()
        } dynamicIsland: { context in
            let s = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label("Focus", systemImage: "target")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tint)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Countdown(state: s).font(.title3.weight(.semibold))
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.attributes.goalTitle).font(.headline).lineLimit(1)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 8) {
                        ProgressView(timerInterval: s.start...s.plannedEnd, countsDown: false) {
                            EmptyView()
                        } currentValueLabel: { EmptyView() }
                        HStack {
                            RatingChange(state: s)
                            Spacer()
                            EndButton()
                        }
                    }
                }
            } compactLeading: {
                Image(systemName: "target")
                    .foregroundStyle(.tint)
                    .accessibilityLabel("Dyme focus")
            } compactTrailing: {
                Countdown(state: s).frame(maxWidth: 52)
            } minimal: {
                ProgressView(timerInterval: s.start...s.plannedEnd, countsDown: false) {
                    EmptyView()
                } currentValueLabel: {
                    Image(systemName: "target")
                }
                .progressViewStyle(.circular)
                .tint(.accentColor)
                .accessibilityLabel("Dyme focus")
            }
            .keylineTint(.accentColor)
        }
    }
}

private struct Countdown: View {
    let state: FocusLiveState
    var body: some View {
        Text(timerInterval: state.start...state.plannedEnd, countsDown: true)
            .monospacedDigit()
            .multilineTextAlignment(.trailing)
            .accessibilityLabel("Time left")
    }
}

private struct RatingChange: View {
    let state: FocusLiveState
    var body: some View {
        if let text = state.ratingChangeText {
            Label("Today \(text)", systemImage: "chart.line.uptrend.xyaxis")
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityLabel("Today's rating change \(text)")
        } else {
            Text("Rating updates when you finish").font(.caption).foregroundStyle(.secondary)
        }
    }
}

private struct EndButton: View {
    var body: some View {
        Button(intent: EndFocusIntent()) {
            Label("End", systemImage: "stop.fill").font(.caption.weight(.semibold))
        }
        .tint(.secondary)
        .accessibilityLabel("End focus session")
    }
}

private struct FocusLockScreenView: View {
    let goal: String
    let state: FocusLiveState
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Focus", systemImage: "target").font(.caption.weight(.semibold)).foregroundStyle(.tint)
                Spacer()
                Text("Ends \(state.plannedEnd.formatted(date: .omitted, time: .shortened))")
                    .font(.caption).foregroundStyle(.secondary)
            }
            HStack(alignment: .firstTextBaseline) {
                Text(goal).font(.headline).lineLimit(1)
                Spacer()
                Countdown(state: state).font(.title2.weight(.semibold))
            }
            ProgressView(timerInterval: state.start...state.plannedEnd, countsDown: false) {
                EmptyView()
            } currentValueLabel: { EmptyView() }
            HStack {
                RatingChange(state: state)
                Spacer()
                EndButton()
            }
        }
    }
}

#Preview("Island expanded", as: .dynamicIsland(.expanded), using: FocusActivityAttributes(goalTitle: "Maths homework")) {
    FocusLiveActivity()
} contentStates: {
    FocusLiveState(start: .now.addingTimeInterval(-600), plannedEnd: .now.addingTimeInterval(900), ratingChange: 4)
}

#Preview("Lock Screen", as: .content, using: FocusActivityAttributes(goalTitle: "Maths homework")) {
    FocusLiveActivity()
} contentStates: {
    FocusLiveState(start: .now.addingTimeInterval(-600), plannedEnd: .now.addingTimeInterval(900), ratingChange: nil)
}
