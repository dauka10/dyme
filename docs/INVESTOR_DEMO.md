# Investor demo: testing the rating, Apple setup, Dynamic Island

*Draft, 16 Dec 2026. Nothing here is built yet except where it says "works today".*

Goal: an investor installs Dyme on **their own iPhone**, sees it rate a day, and sees a focus session live in the
**Dynamic Island**. This doc covers three things: how to prove the engine rates well, every Apple identifier and
service we need, and the Dynamic Island design.

> **No real IDs in this file.** Team ID, bundle ID, key IDs and the `.p8` file go in `Config/Local.xcconfig`,
> `Config/Secrets.xcconfig` (both gitignored) or GitHub Secrets. This file names *what* to create and *where* the value goes.

---

## 1. How to test the engine's ability to rate

Three levels, cheapest first. Levels 1 and 2 need no Apple account.

### Level 1: the engine alone (works today, 1 minute)

```sh
cd Packages/DymeCore
swift test                          # 85 tests, incl. 100 hand-judged cases + 5,000 generated days
swift run behavior-report           # markdown report: agreement, confusion matrix, every case
swift run behavior-report --export 20   # 20 generated days as JSONL: narrative + engine's verdict
```

Result on 16 Dec 2026: **90/100 same band, 0 cases off by two bands or more**, all invariants green (more scrolling
never raises the rating, more progress never lowers it, sick days never cost points).

**Be honest with investors about this number.** The 100 cases were judged by the same agent that tuned the engine
(`OPENQUESTIONS.md` C1), so 90/100 overstates real-world fit. What makes it credible:
1. **Parent panel** (`tools/parent-panel/`): 3–5 parents label 30 exported days (narrative only, no verdict). Report their agreement with the engine.
2. **Model panel** (track 3, task 4): several AI models label the same synthetic days; agreement between them and the
   engine finds candidate bugs. Synthetic days only, never real people's data.
3. **"Was this fair?" 👍/👎** in the pilot (track 3, task 5): the first real-family accuracy number.

A good investor slide: *"Engine agrees with parents on N of 30 days; here are the 3 it got wrong and how we fix them."*

### Level 2: the app in the simulator (works today)

```sh
xcodegen generate
# Run the Dyme scheme on an iPhone 17 Pro simulator with launch arguments:
#   -demo YES -openRating YES      (rating page filled with sample days)
#   -demo YES -openReview YES      (chess-style day review)
```

Shows the full UI with demo data. No real Screen Time or Health data in the simulator.

### Level 3: a real iPhone (needs a paid team; see section 2)

What to check on the device, in order, and record in `OPENQUESTIONS.md`:

| Check | How | Settles |
|---|---|---|
| Screen Time permission appears and is granted | Onboarding → allow | — |
| Detour/goal apps cross thresholds | Pick TikTok as detour, use it 15 min, watch the rating reasons | D3 (thresholds firing) |
| Apple Health arrives | Steps, sleep, workouts show in the reasons next morning | D1 |
| Rating updates during the day | Start a 25-min focus session, finish it, rating moves | — |
| Yesterday re-scores before noon | Check the rating after a night's sleep | C3 |
| Child account (family demo only) | `.child` authorization on a child Apple ID; try to revoke it in Settings | **A1, the big one** |

---

## 2. Apple Developer: everything to create

All identifiers derive from one setting, `DYME_BUNDLE_ID` in `Config/Base.xcconfig` (override it in `Local.xcconfig`).
Written below as `<id>`.

### 2a. Account and keys

| What | Where | Goes into | Status |
|---|---|---|---|
| Apple Developer Program (paid, $99/yr) | developer.apple.com | — | ? |
| **Team ID** | Account → Membership details | `DEVELOPMENT_TEAM` in `Config/Local.xcconfig`; GitHub secret `APPLE_TEAM_ID` | ? |
| **App Store Connect API key** (role Admin) → **Key ID**, **Issuer ID**, `.p8` file | App Store Connect → Users and Access → Integrations | GitHub secrets `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8_BASE64` (see `docs/SHIPPING.md`) | ? |
| OpenAlex API key (optional) | openalex.org/settings/api | `OPENALEX_API_KEY` in `Config/Secrets.xcconfig` | optional |
| APNs key (`.p8`) | Certificates, IDs & Profiles → Keys | **Not needed for the MVP.** Only if the server updates the Live Activity remotely later | not needed |

### 2b. Identifiers (Certificates, IDs & Profiles → Identifiers)

| Identifier | Type | Capabilities to tick | Exists in repo? |
|---|---|---|---|
| `<id>` | App ID | Family Controls, App Groups, HealthKit, iCloud (CloudKit), NFC Tag Reading, Push Notifications (only if remote Live Activity updates) | ✅ |
| `<id>.ShieldConfiguration` | App ID | Family Controls, App Groups | ✅ |
| `<id>.ShieldAction` | App ID | Family Controls, App Groups | ✅ |
| `<id>.DeviceActivityMonitor` | App ID | Family Controls, App Groups | ✅ |
| `<id>.ShareToDyme` | App ID | App Groups | ✅ |
| `<id>.Widgets` | App ID | none | ✅ Live Activity / Dynamic Island (`DymeWidgets`) |
| `group.<id>` | App Group | — | ✅ |
| `iCloud.<id>` | iCloud container | — | ✅ (today used by Groups; track 5 will use its private database) |

Automatic signing in Xcode creates most of these the first time you build to a device. The App Store Connect app
record (My Apps → +) must be created by hand with bundle ID `<id>`.

### 2c. Family Controls: the one that decides the investor plan

| Entitlement | Who can use it | Lets you |
|---|---|---|
| **Family Controls (Development)** | Any paid team, self-serve in Xcode | Run on **your own registered devices** from Xcode |
| **Family Controls (Distribution)** | Only after Apple approves a request, **per bundle ID**: `<id>`, `.ShieldConfiguration`, `.ShieldAction`, `.DeviceActivityMonitor` | TestFlight and the App Store |

Developers report waits of weeks for Distribution (`OPENQUESTIONS.md` A5). Until it's approved, a build with Screen Time
**can't go to TestFlight**, so investors can't install it from a link. Verify the exact terms on Apple's request page.

### 2d. Three ways to put it in investors' hands

| Path | Investor gets | Needs | When |
|---|---|---|---|
| **A. In person** | Your iPhone, or theirs plugged into your Mac | Development entitlement; their device registered (up to 100 iPhones/year) | **Now** |
| **B. TestFlight "demo" build** | TestFlight; rating with sample days + focus sessions + Dynamic Island, **no Screen Time blocking** | The `DymeDemo` target (built, see `docs/TESTFLIGHT.md`); App Store Connect record; Beta App Review only for a public link | **Ready to upload** |
| **C. Full TestFlight** | Everything, including blocking | Family Controls (Distribution) approved for all 4 bundle IDs | When Apple approves |

Recommendation: **A now, B for investors who want it on their own phone, C for the 5-family pilot.**
TestFlight builds expire after 90 days.

---

## 3. Dynamic Island (Live Activity) — built

Built on `feature/dynamic-island`. Try it: run with `-demo YES -startFocus YES`, then go to the Home Screen.
Simulator screenshots hide the island unless you add `--mask=ignored`:
`xcrun simctl io booted screenshot --mask=ignored island.png`. Or tap **Start focus · 25 min** on the Main tab.
The expanded and Lock Screen layouts have Xcode previews in `Extensions/DymeWidgets/FocusLiveActivity.swift`.

It uses **ActivityKit** plus a **Widget Extension**; no special entitlement, no server.
It shows on iPhone 14 Pro and later (Dynamic Island) and on the Lock Screen of every iPhone with iOS 16.1+.
The simulator (iPhone 15 Pro or later) shows it too, so it can be demoed before any Apple approval.

### What it shows during a focus session

| Presentation | Content |
|---|---|
| Compact leading | Goal icon (📚 homework, 🏃 move…) |
| Compact trailing | Countdown `18:42` |
| Minimal (another app also live) | Progress ring |
| Expanded (long-press) | Goal name · elapsed / planned · today's rating change so far · **End** button |
| Lock Screen | Same as expanded |

Why it matters for the pitch: the rating stops being a number you open the app to see. The day is being "played"
live, on the most visible pixels of the phone.

### How it fits the code

1. **DymeCore:** a pure `FocusLiveState` type (goal, start, planned end, today's rating change)
   built from `FocusSessionController` + the engine, with tests. No ActivityKit in DymeCore.
2. **Shared/:** `FocusActivityAttributes: ActivityAttributes` (static: goal; dynamic: `FocusLiveState`), compiled by the
   app and the widget extension.
3. **App:** the app starts/updates/ends the activity the same way it injects `applyShield`/`removeShield` into
   `FocusSessionController`. The **End** button is an App Intent that calls `FocusSessionController.end`, the only allowed way
   to end a session (rule: shield buttons never end a session; the island follows the same path).
4. **project.yml:** new target `DymeWidgets` (`app-extension`, WidgetKit), `NSSupportsLiveActivities: true` in the app's
   Info.plist, App Group shared. Then `xcodegen generate`.

Limits to design around (check against Apple's ActivityKit docs when building): the app must be in the foreground to
start an activity locally; the system ends an activity after about 8 hours; the dynamic data must stay small (~4 KB).

Privacy: the island lives on the device that ran the session, so nothing leaves the child's phone. Show the goal and
today's rating change, never Screen Time minutes.

---

### Demo: the engine rates a choice (15 seconds stand for 1 hour)

Home → **See the engine rate a choice** (demo builds only, or `-demo YES`). Tap **Spend 1 hour on Instagram** or
**…on LinkedIn**. Dyme opens the site in Safari and the Dynamic Island counts down 15 seconds. Then the engine rates
**one hour** of that app on top of today, and the island expands with the verdict. Simulator results on the sample day:

| App | How the demo family set it up | Island | The engine's reason |
|---|---|---|---|
| Instagram | detour app | **−15** | "110 min against a limit of 60." |
| LinkedIn | goal app (job search) | **+6** | "Every goal met." |

What is real and what is compressed:
- **Compressed:** only the waiting. On a real iPhone the threshold is Screen Time's (`MonitorEvents`, e.g. 60 min of
  detour apps). The demo waits 15 seconds instead (`DetourDemo.secondsPerDemoHour`).
- **Real:** the engine and its numbers. It scores a full 60 minutes with the same `BehaviorEngine` as every other day.
- **Not saved:** the demo hour never enters the signal log, so the stored rating doesn't move and every run gives the
  same answer (±1 as the time of day moves).
- **Simulator:** it can't install App Store apps, so the demo opens instagram.com and linkedin.com. On a real iPhone
  with the apps installed, iOS opens the apps instead (universal links).
- **Unverified:** on a real device the 60-minute threshold arrives in the DeviceActivityMonitor extension. Whether that
  extension can update a Live Activity directly is not yet tested; the app (or a notification) may have to show it.

Unattended recording: launch with `-detourDemo instagram` (or `linkedin`); it starts 2 s after launch.
The verdict lands 2–4 s after the countdown reaches 0:00 (engine plus island update).

## 4. Outside services: what to set up, and what not to

Dyme has **no server of its own** on purpose: children's Screen Time and Health data never leave the phone, and
parent ↔ child sync uses the family's own iCloud (CloudKit private database, track 5). So most web-stack services aren't needed.

| Service | Needed? | Why |
|---|---|---|
| Apple Developer Program + App Store Connect | **Yes** | Signing, TestFlight, Family Controls, the app record (section 2) |
| App Store Connect: **Paid Apps agreement, tax and banking** | **Yes, before selling** | Subscriptions (`Config/Dyme.storekit`) can't be sold without it; TestFlight works without it |
| App Store Connect: subscription products | Yes, before the paywall goes live | Create the IDs from `Config/Dyme.storekit`. **Don't turn on Family Sharing** without the owner's approval: it can't be undone |
| CloudKit container `iCloud.<id>` | Yes (exists) | Free within Apple's limits; check them in `docs/UNIT_ECONOMICS.md` (track 6) |
| GitHub Actions secrets | Yes, for TestFlight from CI | Listed in `docs/SHIPPING.md` |
| A **privacy policy page** (any static page) | Yes, before the App Store | Apple asks for a URL; we collect Health and Screen Time data |
| Domain + simple landing page / waitlist | Nice to have for investors | Any static host; no user data |
| OpenAlex key | Optional | Paper verification; works keyless |
| Anthropic / Hugging Face keys | Only for track 3's labelling panel | Run locally on synthetic days, never in the app |
| **Supabase** | **No** | We have no backend. CloudKit already does accounts (iCloud), storage and family sharing for free, and a server holding children's data would add privacy and legal work. Revisit only with a cost line in `docs/UNIT_ECONOMICS.md` |
| **Resend** (email) | **No** | The app sends no email. Pilot invites go out by hand from a person's inbox (track 6), and TestFlight sends its own invites |
| APNs push key | Not for the MVP | Only if a server updates the Live Activity remotely later |
| Analytics / crash reporting SDKs | **Ask first** (repo rule) | Children's data. Use TestFlight's built-in crash reports and feedback for the pilot |

## 5. Five-minute investor script

1. **Problem (30 s):** blockers compete with free iOS Screen Time; parents want proof their kid's day went well.
2. **Start focus (60 s):** "Start focus" → the countdown appears in the Dynamic Island; open TikTok → the shield shows the goal.
3. **The rating (90 s):** `-openRating YES` demo: today's change, reasons, "best move" you missed.
3b. **A choice, rated (45 s):** "Spend 1 hour on Instagram" → 15 s countdown in the island → **−15** with the reason.
   Then LinkedIn as a goal app → **+6**. Say it out loud: "15 seconds stand for an hour; the engine scores the full hour."
4. **The engine (60 s):** the behavior report: 100 cases, 5,000 generated days, invariants, *and* the parent-panel result.
5. **Family (60 s):** parent sees only the rating and band; the child's usage never leaves the child's phone.

## 6. Open items for the owner

- Has the Family Controls (Distribution) request been submitted for all 4 bundle IDs?
