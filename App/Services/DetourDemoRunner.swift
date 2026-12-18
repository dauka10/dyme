import ActivityKit
import SwiftUI
import UIKit
import os
import DymeCore

/// Runs the investor demo "the engine rates your choices" (`DetourDemo`).
///
/// Tap Instagram or LinkedIn → the Dynamic Island counts down 15 s (standing for one hour) while the website opens
/// in Safari → the engine rates that hour on top of today, as it would at a Screen Time threshold, and the island
/// expands with the verdict. On a real iPhone the threshold comes from Screen Time after a real hour.
private let log = Logger(subsystem: "dyme", category: "detourDemo")

@MainActor
final class DetourDemoRunner: ObservableObject {
    @Published private(set) var running: DetourDemo.App?
    @Published private(set) var last: (app: DetourDemo.App, outcome: DetourDemo.Outcome)?

    private var background: UIBackgroundTaskIdentifier = .invalid
    private var task: Task<Void, Never>?

    func start(_ app: DetourDemo.App, behavior: BehaviorModel) {
        guard running == nil else { return }
        endActivities()
        running = app
        let state = DetourDemo.LiveState(app: app, start: Date())
        if ActivityAuthorizationInfo().areActivitiesEnabled {
            _ = try? Activity.request(attributes: DetourActivityAttributes(),
                                      content: ActivityContent(state: state, staleDate: nil), pushType: nil)
        }
        // Dyme goes to the background while the site is open: ask iOS for the 15 seconds we need.
        background = UIApplication.shared.beginBackgroundTask(withName: "Detour demo") { [weak self] in
            self?.finishBackground()
        }
        task = Task { [weak self] in
            try? await Task.sleep(for: .seconds(DetourDemo.secondsPerDemoHour))
            await self?.evaluate(app: app, state: state, behavior: behavior)
        }
        UIApplication.shared.open(app.url)
    }

    /// The threshold: the engine rates one more hour of `app` on top of today. Nothing is saved, so the demo
    /// gives the same answer every time and the real rating doesn't move.
    private func evaluate(app: DetourDemo.App, state: DetourDemo.LiveState, behavior: BehaviorModel) async {
        log.info("threshold reached, rating \(app.rawValue)")
        let now = Date()
        let health = await behavior.snapshot(DayKey(now), now)
        let outcome = DetourDemo.rate(app, system: behavior.system, health: health, now: now)
        log.info("engine done: \(outcome.ratingChangeText)")
        last = (app, outcome)
        var done = state
        done.outcome = outcome
        let alert = AlertConfiguration(title: "Dyme rated 1 h of \(app.name)",
                                       body: "\(outcome.ratingChangeText) today. \(outcome.headline)",
                                       sound: .default)
        for activity in Activity<DetourActivityAttributes>.activities {
            await activity.update(ActivityContent(state: done, staleDate: nil), alertConfiguration: alert)
        }
        running = nil
        finishBackground()
    }

    /// Back in Dyme: the result is on Home, so the island can go.
    func appBecameActive() {
        guard running == nil, last != nil else { return }
        endActivities()
    }

    private func endActivities() {
        for activity in Activity<DetourActivityAttributes>.activities {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
    }

    private func finishBackground() {
        guard background != .invalid else { return }
        UIApplication.shared.endBackgroundTask(background)
        background = .invalid
    }
}

/// Home's "See the engine rate a choice" section (demo only).
struct DetourDemoSection: View {
    @EnvironmentObject var behavior: BehaviorModel
    @EnvironmentObject var runner: DetourDemoRunner

    var body: some View {
        Section {
            Text("Open an app and watch the Dynamic Island. The engine evaluates your choices not after 1 hour of detouring, but after 15 seconds.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            ForEach(DetourDemo.App.allCases, id: \.self) { app in
                Button { runner.start(app, behavior: behavior) } label: {
                    LabeledContent {
                        Text(app.roleText).font(.caption).foregroundStyle(.secondary)
                    } label: {
                        Label("Spend 1 hour on \(app.name)", systemImage: app.systemImage)
                    }
                }
                .disabled(runner.running != nil)
            }
            if let last = runner.last {
                VStack(alignment: .leading, spacing: 4) {
                    Text("1 h of \(last.app.name): \(last.outcome.ratingChangeText) today")
                        .font(.headline)
                    Text(last.outcome.headline).font(.callout)
                }
                .accessibilityElement(children: .combine)
            }
        } header: {
            Text("See the engine rate a choice")
        } footer: {
            Text("Demo: 15 seconds stand for 1 hour. In Safari, since the Simulator can't install App Store apps.")
        }
    }
}
