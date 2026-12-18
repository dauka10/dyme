import Foundation
import SwiftUI
import DymeCore

/// UI state for the behaviour rating: goals, today's verdict, the running rating and its history.
/// All logic lives in DymeCore (BehaviorEngine / BehaviorSystem); this only fetches Health data and publishes.
@MainActor
final class BehaviorModel: ObservableObject {
    @Published private(set) var goals: [BehaviorGoal]
    @Published private(set) var today: BehaviorVerdict?
    @Published private(set) var rating = BehaviorRating()
    @Published private(set) var history: [(date: Date, rating: Double)] = []
    @Published private(set) var kind: DayContext.Kind
    @Published private(set) var healthRequested: Bool
    @Published var message: String?

    let store: BehaviorStore
    let system: BehaviorSystem
    let health = HealthService()

    init(store: BehaviorStore = BehaviorStore()) {
        self.store = store
        system = BehaviorSystem(store: store)
        #if DEBUG || DEMO_BUILD
        DemoData.seedBehaviorIfRequested(system: system)
        #endif
        goals = store.goals
        kind = store.kind(for: DayKey(Date()))
        healthRequested = health.wasRequested || DemoFlag.isOn
        publish()
    }

    func saveGoals(_ new: [BehaviorGoal]) async {
        store.goals = new
        goals = new
        await refresh()
    }

    func setKind(_ new: DayContext.Kind) async {
        store.setKind(new, for: DayKey(Date()))
        kind = new
        await refresh()
    }

    func connectHealth() async {
        do {
            try await health.requestAccess()
            healthRequested = health.wasRequested
            await refresh()
        } catch {
            message = "Couldn't connect Apple Health: \(error.localizedDescription)"
        }
    }

    /// Re-scores today, and yesterday until noon so last night's sleep and late scrolling are counted.
    func refresh(screenTimeAvailable: Bool = true, now: Date = Date()) async {
        guard !goals.isEmpty else { today = nil; publish(); return }
        let cal = Calendar.current
        if cal.component(.hour, from: now) < 12, let y = cal.date(byAdding: .day, value: -1, to: now) {
            let day = DayKey(y)
            _ = try? system.evaluate(day: day, health: await snapshot(day, now), screenTimeAvailable: screenTimeAvailable, now: now)
        }
        let day = DayKey(now)
        kind = store.kind(for: day)
        today = try? system.evaluate(day: day, health: await snapshot(day, now), screenTimeAvailable: screenTimeAvailable, now: now)
        publish()
    }

    /// Today's Health data (sample data in the demo). Also used by the detour demo.
    func snapshot(_ day: DayKey, _ now: Date) async -> HealthSnapshot? {
        #if DEBUG || DEMO_BUILD
        if DemoData.isRequested { return DemoData.health(for: day) }
        #endif
        return await health.snapshot(for: day, now: now)
    }

    private func publish() {
        rating = store.rating
        if today == nil, !goals.isEmpty { today = store.record(for: DayKey(Date()))?.verdict }
        var r = BehaviorRating(value: BehaviorStore.startingRating)
        history = store.all().sorted { $0.key < $1.key }.compactMap { day, rec in
            r.apply(rec.verdict)
            return day.date().map { ($0, r.value) }
        }
    }
}

extension DayContext.Kind {
    var title: String {
        switch self {
        case .normal: "Normal day"
        case .restDay: "Rest day"
        case .sick: "Sick"
        case .travel: "Travelling"
        }
    }
}
