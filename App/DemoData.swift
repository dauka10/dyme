#if DEBUG || DEMO_BUILD
import Foundation
import DymeCore

/// Fills the app with realistic sample data for simulator previews and screenshots.
/// Debug builds with `-demo YES`, and always in the TestFlight demo build (DymeDemo). Launch with `-demo YES` (Xcode scheme argument or `simctl launch … -demo YES`).
/// Optional: `-tab 0…3` opens a specific tab.
enum DemoData {
    static var isRequested: Bool {
        #if DEMO_BUILD
        true
        #else
        UserDefaults.standard.bool(forKey: "demo")
        #endif
    }
    private static let seededKey = "dyme.demo.seeded.v1"

    static func seedIfRequested(system: EvaluationSystem) {
        guard isRequested, !AppGroup.defaults.bool(forKey: seededKey) else { return }

        let goal = Goal(
            title: "Finish my thesis on protein folding",
            keywords: ["protein folding", "transformer", "attention", "structure prediction"],
            dailyTargetMinutes: 120
        )
        GoalStore.save(goal)

        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        // A believable month: mostly good days, a weekend dip, a rough patch, a recovery.
        let pattern: [(focus: Double, read: Double, aligned: Double, detour: Double, resisted: Int, gave: Int)] = [
            (100, 40, 45, 10, 3, 0), (75, 30, 30, 25, 2, 1), (50, 20, 20, 60, 1, 2), (0, 10, 10, 120, 0, 3),
            (25, 0, 15, 90, 1, 2), (100, 50, 50, 5, 4, 0), (125, 45, 60, 0, 3, 0), (75, 35, 40, 15, 2, 0),
            (50, 25, 30, 30, 2, 1), (100, 40, 50, 10, 3, 0), (25, 15, 10, 70, 0, 2), (0, 0, 5, 140, 0, 4),
            (50, 20, 25, 40, 1, 1), (100, 45, 40, 15, 3, 1), (150, 60, 55, 0, 5, 0), (100, 40, 45, 10, 3, 0),
            (75, 30, 35, 20, 2, 0), (125, 50, 50, 5, 4, 0), (100, 35, 40, 15, 2, 1), (50, 25, 30, 35, 1, 1),
        ]

        for (offset, d) in pattern.enumerated() {
            guard let day = cal.date(byAdding: .day, value: -(pattern.count - offset), to: today) else { continue }
            let t = day.addingTimeInterval(9 * 3600)
            var signals: [Signal] = []
            if d.focus > 0 {
                // Split into 25/50-minute sessions.
                var left = d.focus, start = t
                while left > 0 {
                    let m = min(50, left)
                    signals.append(Signal(timestamp: start, kind: .focusSession(.init(
                        start: start, end: start.addingTimeInterval(m * 60), plannedMinutes: m, completed: true, tagID: "demo"))))
                    start = start.addingTimeInterval((m + 10) * 60)
                    left -= m
                }
            }
            if d.read > 0 { signals.append(reading(at: t, minutes: d.read)) }
            if d.aligned > 0 { signals.append(Signal(timestamp: t, kind: .alignedUsage(minutes: d.aligned, source: .deviceActivityThreshold))) }
            if d.detour > 0 { signals.append(Signal(timestamp: t, kind: .detourUsage(minutes: d.detour, source: .deviceActivityThreshold))) }
            for _ in 0..<d.resisted { signals.append(Signal(timestamp: t, kind: .shieldEncounter(resisted: true))) }
            for _ in 0..<d.gave { signals.append(Signal(timestamp: t, kind: .shieldEncounter(resisted: false))) }
            signals.forEach { try? system.log.append($0) }
            _ = try? system.reevaluate(day: DayKey(day), goal: goal)
        }

        // Today so far: one session, some reading, a couple of shields resisted, a little scrolling.
        let now = Date()
        let morning = cal.date(bySettingHour: 9, minute: 0, second: 0, of: now) ?? now
        let todaySignals: [Signal] = [
            Signal(timestamp: morning, kind: .focusSession(.init(
                start: morning, end: morning.addingTimeInterval(50 * 60), plannedMinutes: 50, completed: true, tagID: "demo"))),
            reading(at: morning, minutes: 28),
            Signal(timestamp: morning, kind: .alignedUsage(minutes: 30, source: .deviceActivityThreshold)),
            Signal(timestamp: morning, kind: .detourUsage(minutes: 20, source: .deviceActivityThreshold)),
            Signal(timestamp: morning, kind: .shieldEncounter(resisted: true)),
            Signal(timestamp: morning, kind: .shieldEncounter(resisted: true)),
            // Material for the day review: an afternoon scroll, a session cut short, one shield override.
            Signal(timestamp: morning.addingTimeInterval(4 * 3600), kind: .detourUsage(minutes: 15, source: .deviceActivityThreshold)),
            Signal(timestamp: morning.addingTimeInterval(4 * 3600 + 900), kind: .detourUsage(minutes: 15, source: .deviceActivityThreshold)),
            Signal(timestamp: morning.addingTimeInterval(5 * 3600), kind: .focusSession(.init(
                start: morning.addingTimeInterval(5 * 3600), end: morning.addingTimeInterval(5 * 3600 + 12 * 60),
                plannedMinutes: 50, completed: false, tagID: "demo"))),
            Signal(timestamp: morning.addingTimeInterval(5.5 * 3600), kind: .shieldEncounter(resisted: false)),
        ]
        todaySignals.forEach { try? system.log.append($0) }
        _ = try? system.reevaluate(day: DayKey(now), goal: goal)

        seedInbox()
        AppGroup.defaults.set(true, forKey: seededKey)
    }

    // MARK: Behaviour rating

    private static let behaviorSeededKey = "dyme.demo.behavior.v1"

    /// Goals + 20 rated days, so the Rating card, chart and "Why this rating?" have content.
    static func seedBehaviorIfRequested(system: BehaviorSystem) {
        guard isRequested, !AppGroup.defaults.bool(forKey: behaviorSeededKey) else { return }
        system.store.goals = [.activeCalories(500), .focusMinutes(120), .limit(.userDetour, 60), .sleep(bedtimeHour: 23, hours: 8)]
        let cal = Calendar.current
        for offset in (1...20).reversed() {
            guard let d = cal.date(byAdding: .day, value: -offset, to: Date()) else { continue }
            let day = DayKey(d)
            if offset == 6 { system.store.setKind(.sick, for: day) }
            _ = try? system.evaluate(day: day, health: health(for: day), now: Date())
        }
        AppGroup.defaults.set(true, forKey: behaviorSeededKey)
    }

    /// Made-up but stable Health data: mostly active days, a lazy patch, a couple of late nights.
    static func health(for day: DayKey) -> HealthSnapshot {
        let n = Int(day.rawValue.suffix(2)) ?? 1  // day of month: stable across launches
        let kcal = [620, 540, 180, 90, 450, 700, 560, 300, 510, 650][n % 10]
        let bed = [22.8, 23.1, 25.5, 26, 23.4, 22.9, 23, 24.2, 23, 22.7][n % 10]
        var hourly = (0..<24).map { (8...21).contains($0) ? 300.0 : 0 }
        if kcal < 200 { for h in 13...20 { hourly[h] = 15 } }
        return HealthSnapshot(activeCalories: Double(kcal), steps: Double(kcal * 14), exerciseMinutes: Double(kcal / 15),
                              stepsByHour: hourly, wornHours: 15,
                              // Tonight hasn't happened yet: like HealthKit, today has no sleep record.
                              sleep: day == DayKey(Date()) ? nil : .init(bedtimeHour: bed, hours: bed > 25 ? 5.5 : 7.8))
    }

    private static func reading(at t: Date, minutes: Double) -> Signal {
        Signal(timestamp: t, kind: .reading(.init(
            documentTitle: "Highly accurate protein structure prediction with AlphaFold",
            documentSnippet: "protein structure prediction attention transformer",
            isVerifiedScholarly: true,
            pagesViewed: max(1, Int(minutes / 3)),
            activeSeconds: minutes * 60,
            estimatedWords: Int(minutes * 220)
        )))
    }

    private static func seedInbox() {
        let inbox = ReadingInbox()
        let items: [InboxItem] = [
            InboxItem(title: "Attention Is All You Need", sourceURL: URL(string: "https://arxiv.org/abs/1706.03762"),
                      verification: VerificationResult(status: .verifiedByIdentifier, paper: PaperMetadata(
                        source: .openAlex, openAlexID: "W2626778328", doi: "10.48550/arxiv.1706.03762",
                        title: "Attention Is All You Need",
                        abstract: "The dominant sequence transduction models are based on complex recurrent or convolutional neural networks…",
                        year: 2017, venue: "NeurIPS", authors: ["Ashish Vaswani", "Noam Shazeer"], citedByCount: 100000,
                        openAccessPDF: URL(string: "https://arxiv.org/pdf/1706.03762")),
                        matchedIdentifier: .arxiv("1706.03762"))),
            InboxItem(title: "Highly accurate protein structure prediction with AlphaFold",
                      sourceURL: URL(string: "https://doi.org/10.1038/s41586-021-03819-2"),
                      verification: VerificationResult(status: .verifiedByIdentifier, paper: PaperMetadata(
                        source: .openAlex, doi: "10.1038/s41586-021-03819-2",
                        title: "Highly accurate protein structure prediction with AlphaFold",
                        year: 2021, venue: "Nature", authors: ["John Jumper", "Richard Evans"]),
                        matchedIdentifier: .doi("10.1038/s41586-021-03819-2"))),
            InboxItem(title: "Ileal-lymphoid-nodular hyperplasia…",
                      sourceURL: URL(string: "https://doi.org/10.1016/S0140-6736(97)11096-0"),
                      verification: VerificationResult(status: .retracted, paper: PaperMetadata(
                        source: .crossref, doi: "10.1016/s0140-6736(97)11096-0",
                        title: "RETRACTED: Ileal-lymphoid-nodular hyperplasia, non-specific colitis, and pervasive developmental disorder in children",
                        year: 1998, venue: "The Lancet", authors: ["A.J. Wakefield"], isRetracted: true))),
            InboxItem(title: "lab-meeting-notes.pdf",
                      verification: VerificationResult(status: .notFound)),
        ]
        for (i, var item) in items.enumerated() {
            item.addedAt = Date().addingTimeInterval(Double(-i) * 3600)
            _ = try? inbox.upsert(item)
        }
    }
}
#endif
