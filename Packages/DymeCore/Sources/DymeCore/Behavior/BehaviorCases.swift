import Foundation

/// A hand-judged day: what happened, and what a fair human judge says the rating should do.
///
/// The `expected` band and `why` were written *before* the engine was tuned, so they are the
/// target, not a reflection of the engine. Where the engine still disagrees, the case points at
/// what the engine needs next (see docs/BEHAVIOR_ENGINE.md).
public struct BehaviorCase: Sendable {
    public var id: Int
    public var group: String
    public var title: String
    public var day: BehaviorDay
    public var expected: BehaviorVerdict.Band
    /// Findings a fair judge would point at; the engine should report them.
    public var expectedKinds: Set<BehaviorFinding.Kind>
    public var why: String
}

// MARK: - Builders

private func U(_ app: String, _ c: AppCategory, _ at: Double, _ min: Double, aligned: Bool = false) -> AppUsage {
    AppUsage(app, c, at: at, min, aligned: aligned)
}

/// Hourly steps: ~250/h while awake (08–22), 0 at night, with overrides.
private func hourly(_ overrides: [Int: Double] = [:], still: ClosedRange<Int>? = nil) -> [Double] {
    var a = (0..<24).map { (8...21).contains($0) ? 250.0 : 0 }
    if let still { for i in still { a[i] = 10 } }
    for (k, v) in overrides { a[k] = v }
    return a
}

private func H(kcal: Double? = nil, steps: Double? = nil, ex: Double? = nil, hourly: [Double]? = nil,
               worn: Double? = 15, manual: Bool = false, bed: Double? = nil, slept: Double? = nil) -> HealthSnapshot {
    HealthSnapshot(activeCalories: kcal, steps: steps, exerciseMinutes: ex, stepsByHour: hourly, wornHours: worn,
                   manualWorkout: manual, sleep: bed.map { .init(bedtimeHour: $0, hours: slept ?? 8) })
}

private typealias G = BehaviorGoal

public enum BehaviorCases {
    public static let all: [BehaviorCase] = {
        var out: [BehaviorCase] = []
        var group = ""
        func c(_ id: Int, _ title: String, _ goals: [BehaviorGoal], _ usage: [AppUsage] = [], _ health: HealthSnapshot? = nil,
               _ ctx: DayContext = .init(), _ expected: BehaviorVerdict.Band, _ kinds: Set<BehaviorFinding.Kind> = [], _ why: String) {
            out.append(.init(id: id, group: group, title: title, day: .init(goals: goals, usage: usage, health: health, context: ctx),
                             expected: expected, expectedKinds: kinds, why: why))
        }

        // MARK: A. Movement goals vs. screens
        group = "A. Movement"
        c(1, "2000 kcal goal, 5 h TikTok, watch didn't move", [.activeCalories(2000)],
          [U("TikTok", .shortVideo, 18, 300)], H(kcal: 150, steps: 900, hourly: hourly(still: 17...23)),
          .init(), .strongPenalty, [.doomscroll, .unrealisticGoal],
          "The founding example. Clear conflict, good watch data. The 2000 kcal target is athlete-level, so judge against a realistic cap, but 150 kcal misses any cap.")
        c(2, "Realistic 600 kcal goal, 5 h TikTok, sedentary", [.activeCalories(600)],
          [U("TikTok", .shortVideo, 17, 300)], H(kcal: 120, steps: 1200, hourly: hourly(still: 17...22)),
          .init(), .strongPenalty, [.doomscroll], "Same pattern with a fair goal: the strongest penalty case.")
        c(3, "Goal met, 1 h TikTok in the evening", [.activeCalories(600)],
          [U("TikTok", .shortVideo, 21, 60)], H(kcal: 650, steps: 9000), .init(), .strongReward, [.goalMet],
          "Earned leisure. Scrolling after a goal is met is not a sin.")
        c(4, "Goal met in the morning, then 4 h TikTok", [.activeCalories(600)],
          [U("TikTok", .shortVideo, 19, 240)], H(kcal: 640, steps: 8000), .init(), .reward, [.goalMet, .excessLeisure],
          "Goal done, but 4 h is past a reasonable leisure budget. Still a net positive day.")
        c(5, "10k steps goal, 4k done, 3 h Instagram", [.steps(10000)],
          [U("Instagram", .socialFeed, 12, 180)], H(steps: 4000), .init(), .penalty, [.displacement],
          "Real drift, but 40% progress and steps are partly there.")
        c(6, "TikTok on the treadmill, goal met", [.steps(10000)],
          [U("TikTok", .shortVideo, 17, 120)], H(steps: 11000, hourly: hourly([17: 4000, 18: 3500])), .init(), .strongReward,
          [.goalMet, .movingWhileWatching], "Watching while moving is not doomscrolling. The watch proves it.")
        c(7, "Exercise goal, 0 min, 90 min YouTube", [.exerciseMinutes(30)],
          [U("YouTube", .video, 19, 90)], H(steps: 3000, ex: 0), .init(), .penalty, [.displacement],
          "Missed, with a detour. YouTube is ambiguous, so not the strongest penalty.")
        c(8, "Exercise met, 2.5 h Netflix", [.exerciseMinutes(30)],
          [U("Netflix", .streaming, 20, 150)], H(ex: 35), .init(), .strongReward, [.goalMet], "Goal met; evening TV within budget.")
        c(9, "Missed calorie goal, no detours at all", [.activeCalories(500)],
          [U("WhatsApp", .messaging, 12, 60), U("Maps", .navigation, 9, 30)], H(kcal: 200), .init(), .neutral, [],
          "Missing a goal without screen drift is a life thing, not a behaviour problem. No penalty, little reward.")
        c(10, "Calorie goal met, 3.3 h games", [.activeCalories(500)],
          [U("Clash", .games, 14, 200)], H(kcal: 520), .init(), .reward, [.goalMet],
          "Goal met; heavy gaming but games weigh less than feeds.")
        c(11, "Office day, 2k steps, only 30 min TikTok", [.steps(8000)],
          [U("TikTok", .shortVideo, 13, 30)], H(steps: 2000, hourly: hourly(still: 9...17)), .init(), .neutral, [],
          "Sedentary job, not doomscrolling. The phone didn't cause the miss.")
        c(12, "7 h TikTok, 0 kcal", [.activeCalories(600)],
          [U("TikTok", .shortVideo, 10, 420)], H(kcal: 0, steps: 300, hourly: hourly(still: 10...17)), .init(), .strongPenalty,
          [.doomscroll], "Worst case.")
        c(13, "Workout done, focus goal skipped for TikTok", [.activeCalories(500), .focusMinutes(120)],
          [U("TikTok", .shortVideo, 15, 200)], H(kcal: 520), .init(), .penalty, [.goalMet, .displacement],
          "One goal met, the other fully displaced by 3+ h of feed. Net negative.")
        c(14, "95% of steps, 150 min TikTok in 10 bits", [.steps(10000)],
          (0..<10).map { U("TikTok", .shortVideo, 9 + Double($0), 15) }, H(steps: 9500), .init(), .reward, [.goalProgress],
          "A near miss with moderate scrolling. Positive, not top.")
        c(15, "Exercise met, no detours", [.exerciseMinutes(45)],
          [U("Strava", .fitness, 7, 20)], H(ex: 50), .init(), .strongReward, [.goalMet], "Clean day.")

        // MARK: B. Focus / study
        group = "B. Focus"
        c(16, "3 h focus done, 45 min TikTok", [.focusMinutes(180)],
          [U("TikTok", .shortVideo, 20, 45)], nil, .init(focus: 200), .strongReward, [.goalMet], "Ideal.")
        c(17, "No focus, 6 h of feeds", [.focusMinutes(180)],
          [U("TikTok", .shortVideo, 10, 300), U("Instagram", .socialFeed, 16, 60)], nil, .init(), .strongPenalty,
          [.doomscroll], "Full displacement.")
        c(18, "Half the focus goal, 2 h TikTok", [.focusMinutes(180)],
          [U("TikTok", .shortVideo, 14, 120)], nil, .init(focus: 90), .penalty, [.displacement],
          "Half-done day; the 2 h took the other half.")
        c(19, "Focus met, 200 min untagged YouTube", [.focusMinutes(120)],
          [U("YouTube", .video, 19, 200)], nil, .init(focus: 130), .strongReward, [.goalMet],
          "Goal met; YouTube counts half (100 min), inside the leisure budget.")
        c(20, "Focus from Notion/Xcode only, no NFC", [.focusMinutes(240)],
          [U("Notion", .productivity, 9, 150), U("Xcode", .productivity, 14, 110)], nil, .init(), .reward, [.goalProgress],
          "260 min in work apps, but we can't see what was done in them. Credit, not full.")
        c(21, "Focus goal, no sessions, 2 h messaging", [.focusMinutes(120)],
          [U("WhatsApp", .messaging, 10, 120)], nil, .init(), .neutral, [],
          "Nothing measured for focus, nothing harmful either.")
        c(22, "Focus met but 250 pickups", [.focusMinutes(120)],
          [], nil, .init(focus: 130, pickups: 250), .reward, [.goalMet, .fragmentation],
          "Hit the minutes, but constant checking means shallow focus. Good, not great.")
        c(23, "40 min focus, 300 pickups, 2.5 h feed", [.focusMinutes(180)],
          [U("Instagram", .socialFeed, 11, 150)], nil, .init(focus: 40, pickups: 300), .strongPenalty,
          [.displacement, .fragmentation], "Distracted day across every signal.")
        c(24, "Duolingo 25/20 min, 90 min TikTok", [.categoryMinutes(.education, 20)],
          [U("Duolingo", .education, 8, 25), U("TikTok", .shortVideo, 21, 90)], nil, .init(), .strongReward, [.goalMet],
          "Small goal, met. Leisure within budget.")
        c(25, "Duolingo 0/20, 4 h TikTok", [.categoryMinutes(.education, 20)],
          [U("TikTok", .shortVideo, 12, 240)], nil, .init(), .strongPenalty, [.doomscroll],
          "20 minutes was all it took, and 4 h went to the feed.")
        c(26, "Exam prep: 5h20 focus, 1 h TikTok", [.focusMinutes(300)],
          [U("TikTok", .shortVideo, 21, 60)], nil, .init(focus: 320), .strongReward, [.goalMet], "Excellent day.")
        c(27, "10 h focus goal, 6 h done", [.focusMinutes(600)],
          [U("TikTok", .shortVideo, 22, 30)], nil, .init(focus: 360), .strongReward, [.unrealisticGoal],
          "6 h of focus is a great day. A 10 h target shouldn't turn it into a failure.")
        c(28, "Morning news binge, 30 min focus", [.focusMinutes(120)],
          [U("News", .news, 9, 180)], nil, .init(focus: 30), .penalty, [.displacement],
          "News doomscrolling displaced the goal. News weighs less than TikTok.")
        c(29, "Focus met, then 6.7 h gaming", [.focusMinutes(120)],
          [U("Valorant", .games, 15, 400)], nil, .init(focus: 120), .neutral, [.goalMet, .excessLeisure],
          "Goal met, then the whole rest of the day gone. Cancels out.")
        c(30, "Procrastinated with 4 h TikTok, focus done at night", [.focusMinutes(90)],
          [U("TikTok", .shortVideo, 12, 240)], nil, .init(focus: 100), .reward, [.goalMet, .excessLeisure],
          "Got it done eventually. Positive, with a note about the drift.")

        // MARK: C. Sleep / late night
        group = "C. Sleep"
        c(31, "Bed 23:00 goal, TikTok until 02:00, 5 h sleep", [.sleep(bedtimeHour: 23, hours: 8)],
          [U("TikTok", .shortVideo, 24, 120)], H(bed: 26, slept: 5), .init(), .strongPenalty, [.lateNight, .sleepShort],
          "Revenge bedtime procrastination with a measured cost.")
        c(32, "Sleep goal met, TikTok earlier in evening", [.sleep(bedtimeHour: 23, hours: 8)],
          [U("TikTok", .shortVideo, 20, 60)], H(bed: 22.8, slept: 8), .init(), .strongReward, [.goalMet], "Ideal.")
        c(33, "45 min YouTube past bedtime, 7.3 h sleep", [.sleep(bedtimeHour: 23, hours: 8)],
          [U("YouTube", .video, 23.2, 45)], H(bed: 24, slept: 7.3), .init(), .neutral, [.lateNight],
          "A bit late, slept a bit less. Small cost, small credit: a wash.")
        c(34, "No goals, TikTok 01:00–04:00", [],
          [U("TikTok", .shortVideo, 25, 180)], nil, .init(), .penalty, [.lateNight, .noGoals],
          "Even without goals, 3 h of scrolling deep into the night hurts tomorrow. Smaller penalty than with a sleep goal.")
        c(35, "Sleep sounds app at bedtime, goal met", [.sleep(bedtimeHour: 23.5, hours: 7.5)],
          [U("Calm", .music, 23.5, 60)], H(bed: 23.5, slept: 8), .init(), .strongReward, [.goalMet],
          "Audio at bedtime is not a detour.")
        c(36, "Late messaging with partner, 7.5/8 h", [.sleep(bedtimeHour: 23, hours: 8)],
          [U("WhatsApp", .messaging, 23.2, 40)], H(bed: 23.8, slept: 7.5), .init(), .reward, [],
          "Talking to a person isn't scrolling. Mostly met.")
        c(37, "Watch charging overnight, TikTok after bedtime", [.sleep(bedtimeHour: 23, hours: 8)],
          [U("TikTok", .shortVideo, 23.5, 90)], H(worn: 10), .init(), .penalty, [.lateNight, .insufficientData],
          "No sleep data, but the phone itself proves 90 min of scrolling after bedtime.")
        c(38, "Teen: bed 22:00 goal, gaming until 01:00", [.sleep(bedtimeHour: 22, hours: 9)],
          [U("Fortnite", .games, 22.5, 150)], H(bed: 25, slept: 6), .init(), .strongPenalty, [.lateNight, .sleepShort],
          "Large miss with a clear cause.")
        c(39, "Jet lag: TikTok at midnight, 6 h sleep", [.sleep(bedtimeHour: 23, hours: 8)],
          [U("TikTok", .shortVideo, 24, 120)], H(bed: 26, slept: 6), .init(.travel), .neutral, [.contextExempt],
          "Time zones make bedtime meaningless today.")
        c(40, "30 min TikTok in bed before bedtime, slept on time", [.sleep(bedtimeHour: 23, hours: 8)],
          [U("TikTok", .shortVideo, 22.3, 30)], H(bed: 22.9, slept: 8.1), .init(), .strongReward, [.goalMet],
          "Stopped in time. That's the behaviour we want.")

        // MARK: D. Limits
        group = "D. Limits"
        c(41, "Short-video limit 60, used 45", [.limit(.shortVideo, 60)],
          [U("TikTok", .shortVideo, 20, 45)], nil, .init(), .reward, [.limitKept],
          "Kept the limit. Holding back earns less than achieving.")
        c(42, "Limit 60, used 180", [.limit(.shortVideo, 60)],
          [U("TikTok", .shortVideo, 18, 180)], nil, .init(), .strongPenalty, [.limitExceeded], "3× over a limit the user set.")
        c(43, "Limit 60, used 75", [.limit(.shortVideo, 60)],
          [U("TikTok", .shortVideo, 20, 75)], nil, .init(), .neutral, [], "A 15 min slip. Not worth a penalty.")
        c(44, "Instagram limit kept, moved to TikTok", [.limit(.socialFeed, 30)],
          [U("Instagram", .socialFeed, 12, 30), U("TikTok", .shortVideo, 18, 200)], nil, .init(), .penalty, [.substitution],
          "Kept the letter of the limit, broke its spirit.")
        c(45, "Overall detour limit 120, used ~90 effective", [.limit(nil, 120)],
          [U("TikTok", .shortVideo, 19, 60), U("YouTube", .video, 21, 60)], nil, .init(), .reward, [.limitKept], "Within budget.")
        c(46, "Overall limit 120, used 400", [.limit(nil, 120)],
          [U("TikTok", .shortVideo, 10, 250), U("Instagram", .socialFeed, 15, 150)], nil, .init(), .strongPenalty, [.limitExceeded],
          "More than 3× over.")
        c(47, "Quitting TikTok (limit 0), relapsed 10 min", [.limit(.shortVideo, 0)],
          [U("TikTok", .shortVideo, 22, 10)], nil, .init(), .penalty, [.limitExceeded],
          "Zero-limit relapse matters, but it was short. Mild.")
        c(48, "Games limit kept and focus met", [.limit(.games, 60), .focusMinutes(120)],
          [U("Clash", .games, 20, 50)], nil, .init(focus: 130), .strongReward, [.limitKept, .goalMet], "Both goals done.")
        c(49, "Limit 60, used exactly 60", [.limit(.shortVideo, 60)],
          [U("TikTok", .shortVideo, 20, 60)], nil, .init(), .reward, [.limitKept], "On the line counts as kept.")
        c(50, "Streaming limit 120, 5 h binge", [.limit(.streaming, 120)],
          [U("Netflix", .streaming, 14, 300)], nil, .init(), .strongPenalty, [.limitExceeded], "2.5× over an explicit limit.")

        // MARK: E. Data quality
        group = "E. Data quality"
        c(51, "Watch not worn, 2 h TikTok", [.activeCalories(600)],
          [U("TikTok", .shortVideo, 19, 120)], H(kcal: 30, worn: 0), .init(), .neutral, [.insufficientData],
          "Can't tell whether they moved. Never penalise on missing data.")
        c(52, "Watch worn 3 h, 5 h TikTok", [.activeCalories(600)],
          [U("TikTok", .shortVideo, 15, 300)], H(kcal: 100, worn: 3), .init(), .penalty, [.insufficientData, .excessLeisure],
          "Move goal is unknown, but 5 h of feed is visible on its own.")
        c(53, "No Health permission, 1 h TikTok", [.steps(10000)],
          [U("TikTok", .shortVideo, 20, 60)], nil, .init(), .neutral, [.insufficientData], "Nothing to judge.")
        c(54, "Screen Time missing, no sessions", [.focusMinutes(120)],
          [], nil, .init(screenTimeAvailable: false), .neutral, [.insufficientData], "Nothing to judge.")
        c(55, "Goal met, no hourly data, 100 min TikTok", [.activeCalories(600)],
          [U("TikTok", .shortVideo, 20, 100)], H(kcal: 610, worn: 16), .init(), .strongReward, [.goalMet], "Clean.")
        c(56, "Indoor cycling: 900 kcal, 200 steps", [.activeCalories(600)],
          [], H(kcal: 900, steps: 200), .init(), .strongReward, [.goalMet], "Calories count; steps are irrelevant to this goal.")
        c(57, "Phone-only steps, 2.5k, 4 h TikTok", [.steps(10000)],
          [U("TikTok", .shortVideo, 12, 240)], H(steps: 2500, worn: nil), .init(), .strongPenalty, [.displacement],
          "No watch, but while scrolling the phone is in their hand, so its step count is trustworthy.")
        c(58, "Manually logged 60 min workout, 100 min TikTok", [.exerciseMinutes(30)],
          [U("TikTok", .shortVideo, 21, 100)], H(ex: 60, manual: true), .init(), .reward, [.goalMet],
          "Probably true; manual entries get partial trust.")
        c(59, "Screen Time reports 30 h of use", [.focusMinutes(120)],
          [U("TikTok", .shortVideo, 0, 1200), U("YouTube", .video, 0, 600)], nil, .init(), .neutral, [.dataAnomaly],
          "Duplicated report data. Never act on impossible numbers.")
        c(60, "Simple: 450/400 kcal, no screens", [.activeCalories(400)],
          [], H(kcal: 450, worn: 10), .init(), .strongReward, [.goalMet], "Baseline sanity.")

        // MARK: F. Context
        group = "F. Context"
        c(61, "Sick: 50 kcal, 5 h TikTok", [.activeCalories(600)],
          [U("TikTok", .shortVideo, 11, 300)], H(kcal: 50), .init(.sick), .neutral, [.contextExempt],
          "Sick people lie in bed and scroll. No judgment.")
        c(62, "Rest day: no exercise, 4 h Netflix", [.exerciseMinutes(30)],
          [U("Netflix", .streaming, 15, 240)], H(ex: 0), .init(.restDay), .neutral, [.contextExempt], "Planned rest.")
        c(63, "Rest day: 7 h TikTok", [.focusMinutes(120)],
          [U("TikTok", .shortVideo, 10, 420)], nil, .init(.restDay), .penalty, [.contextExempt, .excessLeisure],
          "Rest is fine; 7 h of feed is not rest.")
        c(64, "Travel: 18k steps, 2.5 h TikTok on plane", [.steps(10000)],
          [U("TikTok", .shortVideo, 9, 150)], H(steps: 18000), .init(.travel), .strongReward, [.goalMet], "Great.")
        c(65, "Travel: 100 kcal, 5 h streaming on flight", [.activeCalories(600)],
          [U("Netflix", .streaming, 9, 300)], H(kcal: 100), .init(.travel), .neutral, [.contextExempt],
          "You can't run on a plane.")
        c(66, "Sick but did 60 min of focus", [.focusMinutes(120)],
          [U("YouTube", .video, 15, 120)], nil, .init(.sick, focus: 60), .reward, [.goalProgress],
          "Worked through illness. Give credit for what was done.")
        c(67, "Rest day, nothing tracked", [.exerciseMinutes(30)],
          [], H(ex: 0), .init(.restDay), .neutral, [.contextExempt], "Nothing to judge.")
        c(68, "Rest day but trained anyway", [.exerciseMinutes(30)],
          [], H(ex: 60), .init(.restDay), .strongReward, [.goalMet], "Rest days switch off penalties, not rewards.")
        c(69, "Sick, slept 10 h", [.sleep(bedtimeHour: 23, hours: 8)],
          [], H(bed: 22, slept: 10), .init(.sick), .strongReward, [.goalMet], "Sleep goal met.")
        c(70, "Rest day, but blew the TikTok limit", [.limit(.shortVideo, 60)],
          [U("TikTok", .shortVideo, 13, 200)], nil, .init(.restDay), .penalty, [.limitExceeded],
          "A limit the user set still applies on a rest day, but rest softens it.")

        // MARK: G. Ambiguous / aligned apps
        group = "G. Ambiguous apps"
        c(71, "Lecture videos on YouTube, tagged aligned", [.focusMinutes(120)],
          [U("YouTube", .video, 10, 150, aligned: true)], nil, .init(), .reward, [.goalProgress],
          "Probably real study; can't verify, so partial credit.")
        c(72, "YouTube 150 min untagged, no focus", [.focusMinutes(120)],
          [U("YouTube", .video, 10, 150)], nil, .init(), .penalty, [.displacement], "Untagged video displaced the goal.")
        c(73, "Job search: LinkedIn 90 min aligned + 30 min focus", [.focusMinutes(120)],
          [U("LinkedIn", .socialFeed, 10, 90, aligned: true)], nil, .init(focus: 30), .reward, [.goalProgress],
          "LinkedIn is a feed, but here it serves the goal.")
        c(74, "Coding day with 2 h Reddit", [.focusMinutes(180)],
          [U("Xcode", .productivity, 9, 280), U("Reddit", .socialFeed, 13, 120)], nil, .init(), .reward, [.goalMet],
          "Goal reached through work apps; Reddit is within the leisure budget.")
        c(75, "Spanish via Netflix in Spanish, tagged", [.categoryMinutes(.education, 30)],
          [U("Netflix", .streaming, 20, 90, aligned: true)], nil, .init(), .reward, [],
          "Plausible immersion learning; partial trust.")
        c(76, "Workout video on YouTube + watch confirms", [.exerciseMinutes(30)],
          [U("YouTube", .video, 7, 35, aligned: true)], H(ex: 32), .init(), .strongReward, [.goalMet], "Two signals agree.")
        c(77, "Yoga video tagged, watch shows 0 exercise", [.exerciseMinutes(30)],
          [U("YouTube", .video, 7, 35, aligned: true)], H(ex: 0, hourly: hourly(still: 7...7)), .init(), .neutral, [],
          "Gentle yoga often doesn't register as exercise. Conflicting evidence → no verdict.")
        c(78, "\"Content creator\": TikTok 180 tagged aligned + 60 focus", [.focusMinutes(120)],
          [U("TikTok", .shortVideo, 14, 180, aligned: true)], nil, .init(focus: 60), .neutral, [.distrustedTag],
          "Maybe true, maybe a loophole. Don't reward, don't punish.")
        c(79, "Kindle 130 min", [.focusMinutes(120)],
          [U("Kindle", .reading, 20, 130)], nil, .init(), .reward, [.goalProgress], "Reading counts, at app-level trust.")
        c(80, "Slack all day, no sessions", [.focusMinutes(120)],
          [U("Slack", .messaging, 9, 200)], nil, .init(), .neutral, [], "Busy, not distracted, not focused.")

        // MARK: H. Balanced days / earned leisure
        group = "H. Balanced"
        c(81, "All three goals met, 90 min TikTok", [.activeCalories(600), .focusMinutes(120), .sleep(bedtimeHour: 23, hours: 8)],
          [U("TikTok", .shortVideo, 20, 90)], H(kcal: 650, bed: 22.9, slept: 8), .init(focus: 130), .strongReward, [.goalMet], "Model day.")
        c(82, "All three met, 5 h TikTok", [.activeCalories(600), .focusMinutes(120), .sleep(bedtimeHour: 23, hours: 8)],
          [U("TikTok", .shortVideo, 16, 300)], H(kcal: 650, bed: 22.9, slept: 8), .init(focus: 130), .reward, [.goalMet, .excessLeisure],
          "Everything done; the extra scrolling costs something.")
        c(83, "Move + sleep met, focus 50%, 1 h TikTok", [.activeCalories(600), .focusMinutes(120), .sleep(bedtimeHour: 23, hours: 8)],
          [U("TikTok", .shortVideo, 20, 60)], H(kcal: 650, bed: 22.9, slept: 8), .init(focus: 60), .reward, [.goalMet],
          "Mostly good.")
        c(84, "No goals, 5 h TikTok (daytime)", [],
          [U("TikTok", .shortVideo, 12, 300)], nil, .init(), .neutral, [.noGoals],
          "Goal-relative engine: with no goal there's no conflict to judge. Nudge them to set one.")
        c(85, "Focus met, 2 h games with friends", [.focusMinutes(120)],
          [U("Minecraft", .games, 19, 120)], nil, .init(focus: 125), .strongReward, [.goalMet], "Healthy.")
        c(86, "95% calorie goal, 100 min TikTok", [.activeCalories(600)],
          [U("TikTok", .shortVideo, 20, 100)], H(kcal: 570), .init(), .reward, [.goalProgress], "Near miss, mild scrolling.")
        c(87, "Steps met, sleep wrecked by late TikTok", [.steps(10000), .sleep(bedtimeHour: 23, hours: 8)],
          [U("TikTok", .shortVideo, 24.5, 150)], H(steps: 11000, bed: 27, slept: 5), .init(), .penalty, [.lateNight, .sleepShort],
          "One goal achieved, one sabotaged by scrolling.")
        c(88, "Deep work 250 min, few pickups, slept well", [.focusMinutes(240), .sleep(bedtimeHour: 23, hours: 8)],
          [], H(bed: 22.5, slept: 8), .init(focus: 250, pickups: 60), .strongReward, [.goalMet], "Best case.")
        c(89, "Marathon (1800 kcal), 200 min TikTok after", [.activeCalories(600)],
          [U("TikTok", .shortVideo, 17, 200)], H(kcal: 1800, hourly: hourly(still: 17...20)), .init(), .strongReward, [.goalMet],
          "Lying down after a marathon is earned. Overachievement should buy leisure.")
        c(90, "60% focus, no detours", [.focusMinutes(120)],
          [U("WhatsApp", .messaging, 18, 60)], nil, .init(focus: 72), .reward, [.goalProgress], "Honest partial progress.")

        // MARK: I. Gaming the engine
        group = "I. Adversarial"
        c(91, "60k steps (phone on a shaker)", [.steps(10000)],
          [], H(steps: 60000), .init(), .neutral, [.dataAnomaly], "Implausible; don't reward.")
        c(92, "10 h focus session left running overnight", [.focusMinutes(180)],
          [], nil, .init(focus: 600), .neutral, [.dataAnomaly], "Implausible; don't reward.")
        c(93, "TikTok limit kept, switched to YouTube Shorts", [.limit(.shortVideo, 60)],
          [U("TikTok", .shortVideo, 12, 50), U("YouTube", .video, 15, 200)], nil, .init(), .penalty, [.substitution],
          "Substitution through a loophole category.")
        c(94, "Sandbagged 500-step goal, 6.7 h TikTok", [.steps(500)],
          [U("TikTok", .shortVideo, 10, 400)], H(steps: 600), .init(), .penalty, [.trivialGoal, .excessLeisure],
          "A goal set to be impossible to miss shouldn't cover a 7 h scroll day.")
        c(95, "Everything tagged aligned: 7 h feeds", [.focusMinutes(120)],
          [U("TikTok", .shortVideo, 10, 300, aligned: true), U("Instagram", .socialFeed, 16, 120, aligned: true)], nil, .init(),
          .penalty, [.distrustedTag], "Tags on feed apps can't launder 7 h of scrolling.")

        // MARK: J. Timing and trade-offs
        group = "J. Timing"
        c(96, "14:00 check: 100/600 kcal, 150 min TikTok so far", [.activeCalories(600)],
          [U("TikTok", .shortVideo, 9, 150)], H(kcal: 100), .init(at: 14), .neutral, [.pending],
          "Still time for an evening run. Warn, don't punish yet.")
        c(97, "14:00 check: focus already met", [.focusMinutes(120)],
          [U("TikTok", .shortVideo, 12, 30)], nil, .init(at: 14, focus: 130), .strongReward, [.goalMet], "Done early.")
        c(98, "21:00 check: 150/600 kcal, 4 h TikTok", [.activeCalories(600)],
          [U("TikTok", .shortVideo, 15, 240)], H(kcal: 150, hourly: hourly(still: 15...19)), .init(at: 21), .penalty, [.displacement],
          "Almost no time left; most of the penalty applies.")
        c(99, "Chose a long workout over focus, no detours", [.activeCalories(600), .focusMinutes(120)],
          [], H(kcal: 700), .init(), .reward, [.goalMet], "A trade-off between goals, not a failure.")
        c(100, "Both goals at 0, no detours, 5 h messaging", [.activeCalories(600), .focusMinutes(120)],
          [U("WhatsApp", .messaging, 10, 300)], H(kcal: 80), .init(), .neutral, [],
          "Something else took the day (family, emergency?). We can't see a behaviour problem.")
        return out
    }()
}
