# Dyme: instructions for every agent working in this repo

Dyme is a **verified day rating for families**. A parent and a child set goals together. The child's iPhone verifies
the day from evidence (Screen Time, Apple Health, focus sessions) and rates it, like a chess engine rating a game. The
parent sees the rating, and uses Dyme for their own day too. Parents buy one **family subscription**.
**Schools are not a target** (dropped 15 Dec 2026).

Read before you start: [`docs/FAMILY.md`](docs/FAMILY.md) (the strategy, the tracker feedback, Apple facts with
sources), [`docs/BEHAVIOR_ENGINE.md`](docs/BEHAVIOR_ENGINE.md) (the rating engine). Background:
`claude/CLAUDE.md` (business review), `docs/OPPORTUNITIES.md` (platform research; its school parts are out of scope).

Unsettled questions (what a child can switch off, what a parent may see, prices…) live in
[`OPENQUESTIONS.md`](OPENQUESTIONS.md). Check it before you build on an assumption, and update it when you settle one.

## Start here

1. Your teammate will tell you their track ("I'm on track 3"). Read that track below; it is your brief. If they don't
   name a track, ask which one. Don't start another track's work, and don't fill in an owner name: **Owner** is
   blank on purpose.
2. Follow `CONTRIBUTING.md`: branch from `main`, small PRs, CI green, one review. **Never commit to `main`.**
3. Before you finish any change, run `(cd Packages/DymeCore && swift test)`. If you touched the app, also run
   `xcodegen generate` and a simulator build. Your teammate may not be a programmer: explain what you did in plain
   words, and show screenshots for UI work (the `-demo YES` launch argument fills the app with sample data).

## Product principles

1. **Verification, not blocking.** The product is the rating: it proves progress. Blocking is one lever the family
   can use (for example, games unlock once the focus goal is verified). It is never the whole app.
2. **Simple to switch on, hard to switch off.** For a child: Screen Time access approved by the parent, which the
   child can't remove alone. For an adult: a single button, plus friction to unlock. No QR codes or stickers in the main flow.
3. **Never shame.** Every penalty is explained and paired with the better move. Missing data, sick days and rest days
   never cost points. Children see encouragement, not punishment.
4. **Build to what users already say.** Competitors' App Store reviews are our requirements list (track 6).
5. **Don't spend into the red.** Any paid feature, server or ad spend needs a cost line in `docs/UNIT_ECONOMICS.md` (track 6).

## Rules that apply to every track

- **Logic goes in `Packages/DymeCore` with tests; views stay thin.** Scoring never lives in a SwiftUI view.
- **Edit `project.yml`, never `Dyme.xcodeproj` by hand.** Run `xcodegen generate` (version 2.45.4) and commit both.
- **Children's data:** collect the minimum. Screen Time and Health data never leave the device they were measured on. Across
  devices (child → parent), send only what `docs/FAMILY.md` allows: the rating, the band, and reasons drawn from our own
  signals. Never use the CloudKit *public* database or the Groups leaderboard for children. Ask before adding any
  analytics, crash reporter or third-party SDK.
- **No secrets in git.** Keys go in `Config/Secrets.xcconfig` (gitignored) or GitHub Secrets. No API keys or team IDs
  in shared files. Bundle IDs only through `$(DYME_BUNDLE_ID)`.
- **Tests never call the network.** Use `StubHTTP` (see `ScholarlyTests.swift`).
- **A focus session without a tag scores the same as a tagged one.** A session started from a button or another
  device (`tagID == nil`) must produce the same score as the same session started with a sticker.
- **Shield buttons never end a session.** They only record a `shieldEncounter`. Ending a session goes through
  `FocusSessionController`.
- Builds need macOS and Xcode 26. Screen Time shielding and NFC work only on a physical iPhone with a paid developer team.
- **Unverified platform behaviour is labelled as unverified** until someone tests it on a real device or finds Apple's
  documentation. The big one: whether a child can revoke parent-approved access in Settings.
- **Engine changes must keep these tests green:**
  - `BehaviorEngineTests`: agreement with the 100 hand-judged cases stays at or above 90/100.
  - `BehaviorInvariantTests`: on 5,000 generated days, more scrolling never raises the rating, more progress never lowers it, and sick days are never penalised.
  Never lower a floor to make a change pass. Explain the trade-off instead.
- Debug launch arguments: `-demo YES`, `-tab N`, `-openReview YES`, `-openRating YES`, `-debugPro YES`.

## Map

| Area | Where |
|---|---|
| Behaviour rating engine (goals × Screen Time × Health → rating change) | `Packages/DymeCore/Sources/DymeCore/Behavior/` |
| 100 hand-judged cases + report | `Behavior/BehaviorCases.swift`, `docs/BEHAVIOR_CASES.md` (`swift run behavior-report`) |
| Generated days for scale tests / labelling | `Behavior/BehaviorScenarios.swift`, `swift run behavior-report --export 2000 > days.jsonl` |
| Older 0–10 day score (focus/reading/shields) + chess-style review | `DymeCore/Evaluation/`, `App/Views/ReviewView.swift` |
| Rating UI, Apple Health | `App/BehaviorModel.swift`, `App/Views/BehaviorViews.swift`, `App/Services/HealthService.swift` |
| Screen Time permission, shields, locks | `AppModel.requestAuthorization`, `App/Services/ShieldManager.swift`, `QRLockShield.swift` |
| Stickers and QR codes (leaving the main flow, track 4) | `App/Services/NFCService.swift`, `ClassroomKeys.swift`, `DymeCore/NFC`, `DymeCore/QR` |
| Subscriptions | `App/Services/Store.swift`, `App/Views/PaywallView.swift`, `Config/Dyme.storekit` |

## Architecture

**Targets.** The app (`App/` + `Shared/`) and four extensions (`Extensions/*`). Each extension also compiles `Shared/`.
Every target links `DymeCore`.

- `ShieldConfiguration`: the shield UI. It shows the goal.
- `ShieldAction`: shield buttons record `shieldEncounter`. They do not end the session.
- `DeviceActivityMonitor`: usage thresholds become aligned or detour signals. Event names live in `Shared/MonitorEvents.swift`.
- `ShareToDyme`: share sheet. A PDF, URL or text is verified and added to the reading inbox.

**DymeCore** has no UI frameworks. State is in the App Group (`Storage/AppGroup.swift`), not in memory: `SignalLog`
(JSONL per day), `ScoreStore`, `GoalStore`, `ReadingInbox`.

**Behaviour rating (the main product).** `DymeCore/Behavior/`, pure Swift, on the device. `BehaviorEngine.evaluate`
turns one `BehaviorDay` (Screen Time by category and hour, Health, focus sessions, pickups, and the day's context:
normal, rest, sick or travel) into a `BehaviorVerdict`: a signed rating change of about −30…+30, with findings that
explain it. `BehaviorRating` starts at 1000 and adds the daily changes. `BehaviorSystem` builds each day from the signal
log and Health. A day runs 05:00 → 05:00. On iPhone, Screen Time arrives only as the `userDetour` / `userAligned`
categories, not as named apps. Tunables are in `BehaviorConfig`; `penaltyScale = 0` makes it progress-only. It is
separate from the older day score below. Rules, cases and direction: `docs/BEHAVIOR_ENGINE.md`.

**Older day score.** `EvaluationSystem.record` appends a signal, re-runs `EvaluationEngine` for that day, and saves to
`ScoreStore`. It returns nil when no goal is set. The engine computes 0–100: 100 × weighted(focus 35%, reading 30%,
aligned apps 20%, shield resistance 15%), renormalised over the components that have data. Each component saturates as
`1 − e^(−x/k)`. The UI divides by 10 and shows it as 0–10. Reading credit = minutes × pace plausibility × goal
relevance × scholarly trust. Default `PenaltyMode` is `.progressOnly`. Tunables are in `EvaluationConfig`.

**Sessions.** `FocusSessionController` starts and ends a session. The app injects `applyShield` and `removeShield`
(`App/Services/ShieldManager.swift`). Tags, while they exist, are signed `dyme://tag/v1/<id>?s=<hmac>` URLs
(`NFC/TagProtocol.swift`).

**Papers.** `PaperVerifier`: cache, then OpenAlex singleton lookup (free), then Crossref or arXiv, then OpenAlex title
search (paid; accept only at ≥ 0.85 similarity). Retracted, withdrawn and missed works are unverified (× 0.7).

---

## Track 1: Native app design (parent and child)
**Owner:** _(name)_

You are the product designer's agent. Goal: an app that a parent and a 10–17-year-old both understand in the first minute.

Context: today's screens were built for one adult. The Main tab shows **two numbers**: the old day score (0–10) and
the new rating (~1000). There is no parent view yet.

Tasks, in order:
1. Audit every screen in the simulator (launch with `-demo YES`, then `-openRating YES` and `-openReview YES`). List the problems for a parent and for a child.
2. Decide the hero number: merge the two scores into one, or rename one so families understand both. Show 2 options as mock-ups and get approval before building.
3. Design the **family flows**:
   - family onboarding: the parent installs → invites the child → the child's phone asks the parent to approve Screen Time access → goals are set together
   - the child's Today screen: rating, reasons, "what earns my game time"
   - the parent's view: each child's rating and band, plus the parent's own day
   - daily goals editor with age-appropriate presets
   - states: no data, sick day, pending (before 22:00), access removed

   If the Figma tools are connected, design in Figma first. Otherwise sketch in SwiftUI previews.
4. Implement in SwiftUI: system components, Dynamic Type, VoiceOver labels, dark mode. Keep the existing accessibility labels working.

Done when: your teammate approves screenshots of every flow and state, and the build plus tests are green.
Don't: change engine numbers or the wording of findings in DymeCore (ask track 3), or show the parent anything `docs/FAMILY.md` doesn't allow.

## Track 2: Branding
**Owner:** _(name)_

You help create a brand that **mothers and fathers trust** and **kids don't hate**. Brand and growth can be the same person (see track 6).

Tasks:
1. Write `docs/BRAND.md`. It covers:
   - positioning in one sentence, for the parent buyer
   - personality and voice rules, with do/don't examples rewritten from real strings in the app (`grep -rn 'Text("' App`); separate tone notes for parents and children
   - palette with contrast ratios, light and dark
   - type scale and icon style

   Decide whether to keep the chess metaphor (rating, "blunder ??", "best move"). It may suit parents and teens, or it may feel cold. Test it on 3 parents.
2. App icon and accent colour in `App/Assets.xcassets` (add the catalog to `project.yml` if it's missing, then `xcodegen generate`).
3. App Store screenshots and captions aimed at parents. Capture them in the simulator with `-demo YES` (and `-openRating YES`).
4. Content for the Threads launch with track 6: a visual style for "my family's week" posts and rating screenshots.
5. Rewrite user-facing strings that break the voice. Engine finding messages live in
   `DymeCore/Behavior/BehaviorEngine.swift`: open a PR to track 3 for those; don't edit them alone.

Done when: `docs/BRAND.md` is approved, the icon builds, and screenshots exist for a 6.9" iPhone.
Don't: claim legal clearance for a name or logo (a person still needs to run a trademark search); use children's photos without written consent.

## Track 3: Engine (verification, family rules, AI models)
**Owner:** _(name)_

You own `DymeCore/Behavior`. Read `docs/BEHAVIOR_ENGINE.md` (especially "The 10 open disagreements" and "AI models")
and `docs/FAMILY.md` first.

Tasks, in order:
1. **Child profiles.** Add a profile to goals and the engine (child or adult, with an age band). Use age-appropriate
   sleep targets and presets. For children: stronger anti-gaming (kids will test every loophole) and gentler wording.
   Add hand-judged family cases from id 101 to `BehaviorCases.swift`, for example:
   - homework focus done, then gaming
   - gaming at 01:00 on a school night
   - "YouTube for homework" tags
   - the child set an easy goal on purpose
   - the parent set an unrealistic goal

   Get a parent to agree with your verdicts before you tune anything.
2. **Earn screen time** (the family loop in `docs/FAMILY.md`): a pure DymeCore rule that turns today's verified
   progress into unlocked detour minutes, for example "focus goal met → 30 min of games". Include tests and invariants: more verified
   progress never earns less time, and missing data never earns or costs time. The app side (ManagedSettings) belongs to track 4.
3. **What the parent may see**: a `FamilyShare` type in DymeCore holding only the fields `docs/FAMILY.md` allows,
   with a test that it can't carry Screen Time minutes. Track 5 sends it.
4. **Labelling panel (offline, synthetic days only).**
   - Export days with `swift run behavior-report --export 2000 > labels/days.jsonl`.
   - Write a small script in `tools/label-panel/`. It sends each day's `narrative` (never the engine's verdict) to several models and asks each for a band plus a one-line reason, as JSON. Ask the models to judge as a parent would.
   - Use at least two providers. For example: Claude (`claude-opus-5-5` for judging, `claude-haiku-5-5` for cheap bulk passes), plus an open model such as Qwen through Hugging Face. Check current model names and prices in each provider's docs before you write code.
   - When models agree with each other but not with the engine, that's a candidate bug. When the models disagree with each other, a person decides.
   - Your teammate runs the script with their own keys, which are never committed. Get their OK on cost before running more than 100 days.
5. **"Was this fair?"**: a 👍/👎 on the rating page, built with track 1, stored on the device and exportable by the
   parent. These answers become the next calibration set, labelled by real families.

Don't: put an LLM in the path that computes the rating; send any real person's data to a cloud model; tune numbers
until the tests pass without explaining the trade-off.

## Track 4: Simple locks instead of QR codes and stickers
**Owner:** _(name)_

Goal (tracker feedback): **switching blocking on is one tap; switching it off is hard.** No QR codes or stickers in the main flow.

Read first: `docs/FAMILY.md` ("How it works on iPhone"), `AppModel.requestAuthorization`, `toggleSession`,
`handleQR`, `FocusSessionController`, `QRLockShield`, `SettingsView`.

Facts (from Apple's WWDC21/22 sessions; sources in `docs/FAMILY.md`):
- **Child's iPhone:** `AuthorizationCenter.requestAuthorization(for: .child)`. A parent in the same Family Sharing group must
  approve. After that, the app can't be deleted without the parent, and the child can't sign out of iCloud.
- **Adult's iPhone:** `.individual`. The user can always revoke it in Settings, so we can only add friction.
- **Unverified:** whether a child can revoke access in Settings. Test this on a real child account first, and report the result in `docs/FAMILY.md`.

Tasks, in order:
1. Write the plan in the PR description and get approval.
2. **Setup:** in onboarding, choose "This iPhone is for: me / my child". Child → `.child` authorization. Me → `.individual`.
3. **Locks:** one "Block" button per lock and one "Start focus" button.
   - Child: unblocking needs the parent, or happens automatically once track 3's earn-screen-time rule says the time is earned.
   - Adult: unblocking needs a 3-second hold plus a 60-second wait, and ending focus early is recorded as a broken session, which already costs rating.
   Put the friction rules in a small DymeCore type with tests.
4. **Remove from the UI:** the classroom-sticker section in Settings, the raised QR scan button and tab (agree the
   replacement with track 1), and the QR-first copy. Keep the DymeCore `NFC`/`QR` code and its tests for now. Deleting them is a
   separate PR once the team confirms they are gone for good.
5. Update README, CONTRIBUTING and `docs/NFC_STICKERS.md`.

Done when, on real devices: a child's phone with parent approval keeps its locks, an adult's locks work with no QR code or sticker, and tests are green.

## Track 5: Connecting devices (parent ↔ child first, then watch and Mac)
**Owner:** _(name)_

Goal: the parent sees each child's rating on their own phone. Later: Dyme on the wrist and on the Mac.

Facts to design around (verify each one against Apple's docs before relying on it):
- A child's Screen Time and Health data stay on the child's phone. Only track 3's `FamilyShare` crosses devices.
- Apple Health data from a watch already reaches its paired phone, so the watch app doesn't need to send it.
- On the Mac, the frontmost app is visible (`NSWorkspace`). Whether Screen Time shielding works on macOS for us is unverified.

Tasks, in order:
1. Write `docs/SYNC.md` first and get it reviewed. It covers the data format, the family link (invitation → acceptance), deletion
   ("remove child" deletes everything), and what happens when the child's phone is offline.
2. **Parent ↔ child link:** CloudKit **private** database with sharing between the family's iCloud accounts (no
   public database, no server of our own unless `docs/UNIT_ECONOMICS.md` has the cost). The child's phone publishes `FamilyShare`
   once a day and on changes; the parent's phone shows it.
3. Add `.watchOS(.v10)` to `Packages/DymeCore/Package.swift`, and keep DymeCore free of UIKit/AppKit.
4. **watchOS app** (a new target in `project.yml`): start/end focus, today's rating and reasons, a complication. It talks to the phone over WatchConnectivity, and the phone stays the source of truth.
5. **macOS menu-bar app** for the parent's own work day: frontmost-app minutes by category (the user maps each app to a category once), the rating, start/end focus.

Done when: a parent sees their child's rating on their own iPhone within a minute of it changing, and the child's
detailed usage never leaves the child's phone.
Don't: block the phone's interface while waiting for another device; sync anything for a child that `docs/FAMILY.md` doesn't list.

## Track 6: Growth and money (new)
**Owner:** _(name, can be the track 2 owner)_

Goal (tracker feedback): know what families will pay, what competitors get wrong, and how to grow without losing money.

Tasks, in order:
1. **Competitor reviews** → `docs/COMPETITOR_REVIEWS.md`.
   - Collect public App Store reviews of 6–10 parental-control and screen-time apps. Read each store's terms first, and collect by hand or with the official feeds.
   - Tag the 1–2★ complaints and the 5★ praise, count them, and turn them into a ranked list: features to build, mistakes to avoid.
   - Quote short excerpts, not whole reviews, and no reviewer names.
2. **Unit economics** → `docs/UNIT_ECONOMICS.md`: a simple spreadsheet-style model covering price, Apple's commission, trial → paid conversion,
   monthly churn, acquisition cost per channel, and server costs (CloudKit is free up to limits: check Apple's current numbers).
   Answer two questions: at what price and acquisition cost do we break even, and what is the most we can spend on ads per month?
3. **Pricing test.** Trackers said $100/year is low and they'd pay up to about 2×. Propose 2–3 price points for **Dyme Family** (annual
   default, Family Sharing on, up to 5 members) and **Dyme Personal**, with a KZ price tier. **Turning on Family Sharing in App Store Connect can't be
   undone**, so get the owner's explicit approval before anyone flips it. Update `Config/Dyme.storekit` to match.
4. **Launch plan:** build in public on Threads, plus parent communities and mothers' groups. Write `docs/LAUNCH.md` with
   10 post drafts, a weekly cadence and what to measure. Posts are drafts for a person to publish: never post on their behalf.
5. **5-family TestFlight pilot:** recruitment message, consent text (in plain words, parent-signed), and a 2-week
   check-in script. Measure: days rated per week, whether the parent opens the app, and willingness to pay.

Don't: invent market numbers (every figure needs a source or the label "assumption"); contact anyone or spend money without the owner's OK.
