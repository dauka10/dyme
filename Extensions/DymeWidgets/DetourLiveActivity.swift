import ActivityKit
import SwiftUI
import WidgetKit
import DymeCore

/// The detour demo in the Dynamic Island: a 15-second countdown (standing for one hour), then the engine's verdict.
struct DetourLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: DetourActivityAttributes.self) { context in
            DetourLockScreenView(state: context.state).padding()
        } dynamicIsland: { context in
            let s = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(s.app.name, systemImage: s.app.systemImage)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(detourColor(s))
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if let o = s.outcome {
                        Text(o.ratingChangeText)
                            .font(.title2.weight(.bold))
                            .foregroundStyle(detourColor(s))
                            .accessibilityLabel("Today's rating \(o.ratingChangeText)")
                    } else {
                        DemoClock(state: s).font(.title3.weight(.semibold))
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    DetourBody(state: s)
                }
            } compactLeading: {
                Image(systemName: s.app.systemImage)
                    .foregroundStyle(detourColor(s))
                    .accessibilityLabel(s.app.name)
            } compactTrailing: {
                if let o = s.outcome {
                    Text(o.ratingChangeText).font(.body.weight(.bold)).foregroundStyle(detourColor(s))
                } else {
                    DemoClock(state: s).frame(maxWidth: 44)
                }
            } minimal: {
                if let o = s.outcome {
                    Text(o.ratingChangeText).font(.caption2.weight(.bold)).foregroundStyle(detourColor(s))
                } else {
                    Image(systemName: s.app.systemImage).foregroundStyle(detourColor(s))
                }
            }
            .keylineTint(detourColor(s))
        }
    }
}

private func detourColor(_ s: DetourDemo.LiveState) -> Color {
    guard let o = s.outcome else { return s.app.isGoalApp ? .blue : .orange }
    return o.ratingChange < -0.5 ? .orange : (o.ratingChange > 0.5 ? .green : .secondary)
}

/// Seconds left until the engine rates the hour. Ticks on its own.
private struct DemoClock: View {
    let state: DetourDemo.LiveState
    var body: some View {
        Text(timerInterval: state.start...state.evaluateAt, countsDown: true)
            .monospacedDigit()
            .multilineTextAlignment(.trailing)
            .accessibilityLabel("Seconds until Dyme rates this hour")
    }
}

private struct DetourBody: View {
    let state: DetourDemo.LiveState
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let o = state.outcome {
                Text("Dyme rated 1 h of \(state.app.name) as a \(state.app.roleText)")
                    .font(.caption).foregroundStyle(.secondary)
                Text(o.headline).font(.callout).lineLimit(3)
            } else {
                ProgressView(timerInterval: state.start...state.evaluateAt, countsDown: false) {
                    EmptyView()
                } currentValueLabel: { EmptyView() }
                .tint(detourColor(state))
                Text("Dyme rates this hour in 15 s (demo: 15 s = 1 h)")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct DetourLockScreenView: View {
    let state: DetourDemo.LiveState
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(state.app.name, systemImage: state.app.systemImage)
                    .font(.headline).foregroundStyle(detourColor(state))
                Spacer()
                if let o = state.outcome {
                    Text("\(o.ratingChangeText) today").font(.title3.weight(.bold)).foregroundStyle(detourColor(state))
                } else {
                    DemoClock(state: state).font(.title3.weight(.semibold))
                }
            }
            DetourBody(state: state)
        }
    }
}

#Preview("Counting", as: .dynamicIsland(.expanded), using: DetourActivityAttributes()) {
    DetourLiveActivity()
} contentStates: {
    DetourDemo.LiveState(app: .instagram, start: .now.addingTimeInterval(-6))
}

#Preview("Rated", as: .dynamicIsland(.expanded), using: DetourActivityAttributes()) {
    DetourLiveActivity()
} contentStates: {
    DetourDemo.LiveState(app: .instagram, start: .now.addingTimeInterval(-20),
                         outcome: .init(ratingChange: -7, headline: "Went over your 60 min detour limit."))
}
