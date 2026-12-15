# Dyme: a verified day rating for families (iOS)

Parents and children set goals together; the phone verifies the day and rates it. Strategy: [docs/FAMILY.md](docs/FAMILY.md).

**Working on this with the team? Start with [CONTRIBUTING.md](CONTRIBUTING.md).**
Using Claude Code? `CLAUDE.md` holds the team tracks (design, branding, engine, buttons, watch/Mac); tell your agent which track you're on.

```
project.yml                 XcodeGen spec → `xcodegen generate` creates Dyme.xcodeproj
Packages/DymeCore/          Pure Swift package (no UI frameworks), tested on macOS
  Evaluation/               EvaluationEngine, config, relevance scorer, ReadingTracker, ScoreHistory
  Storage/                  App Group SignalLog (JSONL per day) + ScoreStore (calendar) + GoalStore
  NFC/TagProtocol.swift     Signed dyme://tag/v1/<id>?s=<hmac> payloads, pairing (personal stickers)
  NFC/SUN.swift             NTAG 424 DNA SUN verification + replay counters (classroom stickers: schools dropped 15 Dec 2026, UI to be removed)
  Evaluation/DayReview      Chess-style review: blunders, best move, hourly score (Pro)
  Behavior/                BehaviorEngine: goals vs. Screen Time + Watch + sleep → rating change (docs/BEHAVIOR_ENGINE.md)
  Session/                  FocusSessionController (tap → shield → tap → record)
  Scholarly/                DOI/arXiv/PMID/OpenAlex ID extraction, OpenAlex + Crossref clients, PaperVerifier
  Storage/ReadingInbox      Shared reading list + stored PDFs (share extension → app)
  EvaluationSystem.swift    record signal → re-score day → save to calendar
  QR/QRLock.swift           Signed dyme://qr/v1/<lock>/<block|unblock> codes for self-imposed app locks
  Groups/                   Friend groups, SharedDayResult (score + streak only), leaderboard ranking
App/                        SwiftUI app tabs: Main (score + calendar + reading list), Groups, QR code, Settings
Shared/                     Code compiled into the app + extensions (selections, monitor event names)
Extensions/
  ShieldConfiguration/      Custom shield UI (shows the goal)
  ShieldAction/             Shield buttons → shieldEncounter signals; only the sticker unlocks
  ShareToDyme/              Share sheet "Send to Dyme": PDF / URL / text → verify → reading inbox
  DeviceActivityMonitor/    Usage thresholds → aligned/detour usage signals
docs/OPPORTUNITIES.md       Benefits, "slits", dead ends, MVP shortlist
docs/NFC_STICKERS.md        Buying, configuring and testing personal + NTAG 424 DNA stickers
Config/Dyme.storekit        Local StoreKit test products (Pro yearly/monthly, 7-day free trial)
```

## Run
```sh
brew install xcodegen && xcodegen generate
(cd Packages/DymeCore && swift test)                 # engine tests
cp Config/Local.example.xcconfig Config/Local.xcconfig   # your team ID for device builds
open Dyme.xcodeproj
```
Screen Time shielding and NFC only work on a **physical device**. Distribution needs Apple's
**Family Controls (Distribution)** entitlement for the app *and each extension*. Request it early.

## Scoring (progress-only by default)
score = 100 · weighted(focus 35%, reading 30%, aligned apps 20%, shield resistance 15%)
Each component saturates (`1 − e^(−x/k)`). Reading credit = minutes × pace plausibility × goal relevance × scholarly trust.
`PenaltyMode.gentle/.strict` subtract up to 15/40 points for detours, for A/B testing the original "penalise" idea.

## Paper verification (OpenAlex)
Order, cheapest first: cache → OpenAlex **singleton** lookup by DOI/arXiv/PMID/W-id (**$0**) → if OpenAlex fails or
hasn't indexed it yet: Crossref (DOIs) or the arXiv API (arXiv IDs) → OpenAlex title search (**$0.001**, accepted only at ≥0.85 title similarity). Retracted/withdrawn works (OpenAlex `is_retracted`, Crossref `updated-by`, arXiv
"withdrawn" comments), retraction notices and misses count as *unverified* (×0.7 reading credit). Works keyless; optional key: copy
`Config/Secrets.example.xcconfig` → `Config/Secrets.xcconfig`. OpenAlex's rule is "one app, one key": every install
shares the key's $1/day budget, so put a proxy in front before scaling.

## Groups (CloudKit)
Friends see only your day score (0–10) and streak: `SharedDayResult` is the only thing uploaded.
Uses the CloudKit public database in `iCloud.$(DYME_BUNDLE_ID)` (`DYME_CLOUD_CONTAINER`). Before release, create the
container in the developer portal and mark `DymeMember.group` **Queryable** in the CloudKit console, then deploy the schema to production.
`-demo YES` uses fake friends instead of CloudKit.

## QR locks
Settings → QR locks: choose apps, then print the block and unblock codes. Scanning one in the QR tab (or with the Camera app)
applies or lifts that lock's shield. Codes are HMAC-signed per install, so they don't work on other phones, and a blocking lock can't be deleted.

## CI / TestFlight
GitHub Actions runs tests + a simulator build on every push and PR; tags `v*` ship to TestFlight.
Setup and secrets: [docs/SHIPPING.md](docs/SHIPPING.md).

## Pro (day review) and paywall
Free: daily score (0–10) and streak. Pro: blunders, best move, hourly score, weekly trend.
StoreKit 2 with the store's own introductory offer (7-day free trial); yearly plan preselected.
Run from Xcode to use `Config/Dyme.storekit`. Debug launch flags: `-demo YES`, `-debugPro YES`, `-openReview YES`.
Before release: create `dyme.pro.annual` / `dyme.pro.monthly` in App Store Connect (one subscription group,
1-week free-trial intro offer), set a low Kazakhstan price tier, and add Terms/Privacy links to the paywall.
