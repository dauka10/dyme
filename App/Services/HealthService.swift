import Foundation
import HealthKit
import DymeCore

/// Reads one day of Apple Health data for the BehaviorEngine. Read-only; nothing leaves the phone.
final class HealthService: @unchecked Sendable {
    static var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    private let store = HKHealthStore()
    /// HealthKit never reveals whether *read* access was granted, so we only remember that we asked.
    private static let requestedKey = "dyme.health.requested"
    var wasRequested: Bool { UserDefaults.standard.bool(forKey: Self.requestedKey) }

    private var readTypes: Set<HKObjectType> {
        [HKQuantityType(.activeEnergyBurned), HKQuantityType(.stepCount), HKQuantityType(.appleExerciseTime),
         HKQuantityType(.heartRate), HKCategoryType(.sleepAnalysis)]
    }

    func requestAccess() async throws {
        guard Self.isAvailable else { return }
        try await store.requestAuthorization(toShare: [], read: readTypes)
        UserDefaults.standard.set(true, forKey: Self.requestedKey)
    }

    /// Activity for the calendar day, plus the night that starts on its evening (bedtime as hours since
    /// the day's midnight: 23.5 = 23:30, 25 = 01:00). Nil when Health isn't connected or has no data.
    func snapshot(for day: DayKey, now: Date = Date(), calendar: Calendar = .current) async -> HealthSnapshot? {
        guard Self.isAvailable, wasRequested, let start = day.date(calendar: calendar),
              let end = calendar.date(byAdding: .day, value: 1, to: start) else { return nil }
        let until = min(end, now)
        guard until > start else { return nil }
        async let kcal = sum(.activeEnergyBurned, .kilocalorie(), start, until)
        async let steps = sum(.stepCount, .count(), start, until)
        async let exercise = sum(.appleExerciseTime, .minute(), start, until)
        async let hourly = hourlySteps(start, until, calendar)
        async let worn = wornHours(start, until)
        async let night = sleep(after: start, now: now)
        let (k, s, e, h, w, sl) = await (kcal, steps, exercise, hourly, worn, night)
        if k == nil && s == nil && e == nil && sl == nil { return nil }
        return HealthSnapshot(activeCalories: k, steps: s, exerciseMinutes: e, stepsByHour: h, wornHours: w, sleep: sl)
    }

    private func predicate(_ start: Date, _ end: Date) -> NSPredicate {
        HKQuery.predicateForSamples(withStart: start, end: end)
    }

    private func sum(_ id: HKQuantityTypeIdentifier, _ unit: HKUnit, _ start: Date, _ end: Date) async -> Double? {
        let d = HKStatisticsQueryDescriptor(
            predicate: .quantitySample(type: HKQuantityType(id), predicate: predicate(start, end)), options: .cumulativeSum)
        return try? await d.result(for: store)?.sumQuantity()?.doubleValue(for: unit)
    }

    private func hourlySteps(_ start: Date, _ end: Date, _ cal: Calendar) async -> [Double]? {
        let d = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(type: HKQuantityType(.stepCount), predicate: predicate(start, end)),
            options: .cumulativeSum, anchorDate: start, intervalComponents: DateComponents(hour: 1))
        guard let collection = try? await d.result(for: store) else { return nil }
        var out = Array(repeating: 0.0, count: 24)
        collection.enumerateStatistics(from: start, to: end) { stat, _ in
            out[cal.component(.hour, from: stat.startDate)] += stat.sumQuantity()?.doubleValue(for: .count()) ?? 0
        }
        return out
    }

    /// Hours with at least one heart-rate sample ≈ hours the watch was on the wrist. Nil = no watch data.
    private func wornHours(_ start: Date, _ end: Date) async -> Double? {
        let d = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: HKQuantityType(.heartRate), predicate: predicate(start, end))], sortDescriptors: [])
        guard let samples = try? await d.result(for: store), !samples.isEmpty else { return nil }
        return Double(Set(samples.map { Int($0.startDate.timeIntervalSince(start) / 3600) }).count)
    }

    private func sleep(after dayStart: Date, now: Date) async -> HealthSnapshot.Sleep? {
        let from = dayStart.addingTimeInterval(18 * 3600), to = dayStart.addingTimeInterval(36 * 3600)
        guard now > from else { return nil }
        let d = HKSampleQueryDescriptor(
            predicates: [.categorySample(type: HKCategoryType(.sleepAnalysis), predicate: predicate(from, to))],
            sortDescriptors: [SortDescriptor(\.startDate)])
        guard let samples = try? await d.result(for: store) else { return nil }
        let asleepValues = Set(HKCategoryValueSleepAnalysis.allAsleepValues.map(\.rawValue))
        // Watch and phone both write sleep; merge overlapping intervals so nothing is counted twice.
        var merged: [(Date, Date)] = []
        for s in samples where asleepValues.contains(s.value) {
            if let last = merged.last, s.startDate <= last.1 {
                merged[merged.count - 1].1 = max(last.1, s.endDate)
            } else {
                merged.append((s.startDate, s.endDate))
            }
        }
        guard let first = merged.first else { return nil }
        let seconds = merged.reduce(0) { $0 + $1.1.timeIntervalSince($1.0) }
        return .init(bedtimeHour: first.0.timeIntervalSince(dayStart) / 3600, hours: seconds / 3600)
    }
}
