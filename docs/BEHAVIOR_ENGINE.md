# Behavior engine: design and direction

Status: first version, 14 Dec 2026. Code: `Packages/DymeCore/Sources/DymeCore/Behavior/`.
All 100 cases with verdicts: [BEHAVIOR_CASES.md](BEHAVIOR_CASES.md) (regenerate with `swift run behavior-report`).

## What it does

`BehaviorEngine.evaluate(BehaviorDay) → BehaviorVerdict` takes one day of evidence from several apps:
- Screen Time, by app category and time of day
- Apple Watch / HealthKit: calories, steps, exercise, steps per hour, hours worn, sleep
- NFC focus sessions and phone pickups
- the day's context: normal, rest day, sick or travel

It judges that evidence against the goals the user set and returns a **signed rating change**
(about −30…+30) with the reasons. `BehaviorRating` keeps the running number (starts at 1000, like chess).

The founding example (goal: burn 2000 kcal; 5 h TikTok; the watch barely moved) comes out
at **−15.2, strong penalty**, with findings `doomscroll` and `unrealisticGoal`.

It is separate from the existing `EvaluationEngine` (focus/reading score 0–100). This engine is the
cross-app "did your behaviour fight your goal?" layer. `BehaviorConfig.penaltyScale = 0` turns it into a
progress-only engine, which keeps the `PenaltyMode` A/B test possible.

## Rules (in evaluation order)

| # | Rule | Effect |
|---|---|---|
| 0 | **Sanity**: >20 h of app use, >50k steps, a >9 h focus session | No verdict (`dataAnomaly`) |
| 1 | **Detour weights** by category: short video 1.0, feeds 0.9, games 0.7, streaming 0.6, long video/news 0.5, browser 0.3, messaging/music/maps 0 | Effective detour minutes |
| 2 | **Movement during use** (steps per hour): ≥500 steps/h = moving (treadmill TikTok is fine); ≤60 = still | Moving minutes don't count against move goals |
| 3 | **Goal realism**: caps of 1000 kcal, 25k steps, 120 min exercise, 480 min focus. Trivial goals earn 30% | `unrealisticGoal` / `trivialGoal` |
| 4 | **Confidence**: watch worn under 4 h → move goal can't be judged; manual workout 0.5; work-app focus 0.65; tagged 0.5 | Scales reward and penalty |
| 5 | **Rewards**: a pool of 20 split over measurable goals. A missed goal earns at most 60%; limits earn 50%. +3 if every goal is met *and* detours stayed in budget | |
| 6 | **Displacement**: an unmet goal plus detours over 30 min → up to −20 per goal, × shortfall × confidence × time of day. Cap −24 | `displacement`, plus `doomscroll` for a ≥60 min feed block |
| 7 | **Excess leisure**: nothing displaced, but detours over 120 min (300 on rest/travel days) → up to −14 | |
| 8 | **Limits**: over by more than 25% → up to −20 (×0.6 on rest days). A kept limit with detours moved to other feeds counts as `substitution` | |
| 9 | **Late night**: detours after the bedtime goal (or 00:30) → up to −10 (−5 without a sleep goal); −5 more if sleep came in over 1 h short | |
| 10 | **Fragmentation**: more than 100 pickups on a day with a focus goal → up to −6 | |
| 11 | **Context**: sick = no penalties; rest day = no displacement; travel = no move or late-night penalties. Rewards always count | |
| 12 | **Time of day**: before 22:00, displacement is scaled by ((h−8)/14)² | `pending` |

## How the 100 cases were judged

I wrote each case and its expected band (strong penalty / penalty / neutral / reward / strong reward),
with a one-line reason, **before** tuning the engine. Ten groups: movement, focus, sleep, limits, data quality,
context, ambiguous apps, balanced days, adversarial and timing.

| Run | Same band | Off by one | Off by two or more |
|---|---|---|---|
| First engine, untuned | 72 | 26 | 2 |
| After 3 rule fixes | **90** | 10 | **0** |

The three fixes from run 1:
1. **Rewards were too generous**: meeting a goal paid +20 whatever else happened. Fix: partial progress pays at most 60%,
   leisure grace dropped to 120 min with a steeper slope, and the all-goals bonus now needs a clean day.
2. **Strong penalties were too weak**: the core doomscroll pattern landed at −11. Fix: displacement up to −20 per goal;
   phone steps count fully (if you're scrolling, the phone is in your hand).
3. **The "aligned" tag was a loophole**: 7 h of feeds tagged as work *raised* the rating. Fix: tags on short video,
   feeds and games earn no goal credit, and the detour counts at 50–80%.

**Caveat:** the same person (me) wrote the labels and tuned the engine, so 90% overstates real-world agreement.
The next calibration set must be labelled by real users and kept out of tuning.

## The 10 open disagreements: direction for the engine

| Case | Me | Engine | What it shows | Direction |
|---|---|---|---|---|
| 7: 0/30 exercise, 90 min YouTube | penalty | neutral | Long video at weight 0.5 hides real detours | **Per-app intent.** Let users classify their YouTube (learning vs. leisure) and learn it from what they watch alongside work |
| 18: half the focus goal, 2 h TikTok | penalty | neutral | Partial credit cancels out the displacement | Decide product-wise whether half-done + heavy drift is negative. If so, cut partial credit when displacement is high |
| 10, 29: goal met, then 3–7 h of games | reward / neutral | strong reward / reward | Games after a goal are judged too gently | **Personal baselines.** "Excess" should be relative to this user's normal week, not a fixed 120 min |
| 22: focus met, 250 pickups | reward | strong reward | Minutes don't capture focus quality | Score **session quality** (pickups *during* the session, longest unbroken block), not just total minutes |
| 27: 10 h focus goal, 6 h done | strong reward | reward | The realism cap helps, but 75% of the cap still counts as a miss | Suggest goal edits on day 3; judge against the user's personal best |
| 73: LinkedIn for a job search, tagged | reward | neutral | The anti-loophole fix (case 95) also blocks legitimate tags | **Trust that is earned.** Tags on feed apps start at 0 and gain credit when outcomes confirm them (applications sent, commits, words written) |
| 74, 83: goal met through work apps / 2 of 3 goals | reward | strong reward | Reward bands near the +12 edge | Mostly label noise. Gather user labels before touching it |
| 95: everything tagged aligned, 7 h feeds | penalty | strong penalty | After the fix, the engine is now *harsher* than me | Same fix as 73: earned trust per tag |

## Scale: 5,000 generated days and invariants

Hand-judged cases set the *direction*; they don't scale. `BehaviorScenarioGenerator` makes any number of seeded random
days, and `BehaviorInvariantTests` checks rules that need no labels on 5,000 of them:
- more scrolling never raises the rating
- more progress never lowers it
- sick days and progress-only mode never subtract
- every verdict is bounded and deterministic

On the first run they found **four real bugs the 100 cases had missed**, all now fixed:
1. Penalties toggled between "displacement" and "excess leisure", so a little extra TikTok could *raise* the rating. Now the leisure cost is max(displacement, excess).
2. Better focus evidence increased trust, which made the penalty for the unfinished part *bigger*. Trust now discounts penalties only for watch data.
3. Breaking a limit could cost less than dodging it through another feed. A broken limit now costs at least the substitution penalty.
4. Penalties under 0.5 points were dropped, which created cliffs. There are no thresholds now.

`swift run behavior-report --export N [seed]` writes generated days as JSONL (a plain-English `narrative` plus the
engine's verdict) for people or models to label.

## In the app

`BehaviorSystem` builds each day from the signal log + `HealthService` (HealthKit) and stores one verdict per day; the
rating is 1000 plus the sum of daily changes. A behaviour day runs 05:00 → 05:00, so scrolling at 01:00 counts as late
night on the evening it belongs to. Yesterday is re-scored until noon to pick up last night's sleep. On iPhone, Screen
Time only says "your detour apps / your goal apps crossed N minutes", so app usage arrives as the `userDetour` /
`userAligned` categories, not as named apps.

## AI models: where they fit

The question was: build our own AI, or have several models (ChatGPT, Claude, Gemini, Qwen) rate and summarise each day?

**Recommendation: the rating stays a deterministic engine. Models help us build it and write the words, but they don't compute the rating.**

| Job | Use | Why |
|---|---|---|
| Compute the rating | This engine, on the phone | Apple keeps Screen Time data on the device, so a cloud model can't see it. Ratings must be identical for identical days (a parent and child must trust the same number, and a deposit feature would pay out on it), explainable line by line, free per user, and they must work offline. A panel of models gives different answers each run and can be argued with ("ignore your rules, I was researching"). |
| Write the day's summary in words | Apple's on-device Foundation Models, from the engine's findings | Free, private, offline; it can only rephrase what the engine decided. |
| Label thousands of synthetic days | A multi-model panel, offline | This is where "many models" pays off: models that agree with each other but not with the engine point at likely bugs. Where the models disagree, a person decides. No user data involved. |
| Our own model | Later, if ever | There is no training data yet. Once 👍/👎 feedback from real users exists, use it to fit the engine's settings first. A custom model makes sense only if the rules hit a ceiling. |

For teammates who don't code: the panel is a script that the Engine track's agent writes (CLAUDE.md, track 3). The
teammate runs one command with their own API keys. Nobody needs a multi-agent framework for this: it is a loop of
API calls plus a vote. A spreadsheet works too. Export the narratives, label 50 days by hand, and compare with the models.

## Roadmap, by value

1. **History**: personal baselines, a streak of relapses, "comeback" bonuses after a bad day. Today every day is judged alone.
2. **Hour-by-hour timeline**: right now displacement is daily. Feed `DayReview` hour by hour so "blunders" point at the exact scroll.
3. **Real labels**: in the Pro review, ask "Was this fair?" (👍/👎) and use the answers as the next calibration set.
4. **Outcome signals**: commits, words written, Anki reviews. These verify "aligned" claims instead of trusting tags.
5. **On-device only**: Screen Time data can't leave the phone (see claude/CLAUDE.md), so the engine stays pure Swift in DymeCore.
6. **Tone**: research in docs/ says penalties drive churn. Ship with `penaltyScale` behind an A/B flag, and phrase every penalty with
   its "better move" (the `DayReview` pattern), never as shame.
